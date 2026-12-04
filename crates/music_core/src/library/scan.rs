//! Recursive, incremental library scanning.

use std::fs;
use std::path::{Path, PathBuf};
use std::time::{Instant, UNIX_EPOCH};

use rusqlite::{params, Connection, OptionalExtension};
use sha2::{Digest, Sha256};
use walkdir::{DirEntry, WalkDir};

use crate::error::{CoreError, CoreResult};
use crate::formats::format_from_path;
use crate::library::db;
use crate::metadata;

#[derive(Debug, Clone)]
pub struct LibraryScanReport {
    pub root_path: String,
    pub scanned: u32,
    pub added: u32,
    pub updated: u32,
    pub removed: u32,
    pub skipped: u32,
    pub failed: u32,
    pub duration_ms: u64,
    pub errors: Vec<String>,
}

#[derive(Debug, Clone, Copy, PartialEq, Eq)]
enum IndexOutcome {
    Added,
    Updated,
    Skipped,
}

/// Walk a folder recursively and upsert only files whose size or mtime changed.
pub fn scan_folder(
    db_path: &Path,
    root_path: &Path,
    artwork_dir: &Path,
    force: bool,
) -> CoreResult<LibraryScanReport> {
    if !root_path.is_dir() {
        return Err(CoreError::InvalidArgument(format!(
            "not a directory: {}",
            root_path.display()
        )));
    }

    let canonical = fs::canonicalize(root_path)?;
    let started = Instant::now();
    fs::create_dir_all(artwork_dir)?;

    let mut connection = db::open_database(db_path)?;
    let folder_id = db::upsert_folder(&connection, &canonical.to_string_lossy())?;

    let mut report = LibraryScanReport {
        root_path: canonical.to_string_lossy().to_string(),
        scanned: 0,
        added: 0,
        updated: 0,
        removed: 0,
        skipped: 0,
        failed: 0,
        duration_ms: 0,
        errors: Vec::new(),
    };

    let transaction = connection.transaction()?;
    for entry in WalkDir::new(&canonical)
        .follow_links(false)
        .into_iter()
        .filter_entry(should_descend)
    {
        let entry = match entry {
            Ok(entry) => entry,
            Err(error) => {
                report.failed += 1;
                push_error(&mut report.errors, error.to_string());
                continue;
            }
        };

        if !entry.file_type().is_file() || format_from_path(entry.path()).is_none() {
            continue;
        }

        report.scanned += 1;
        match index_file(&transaction, entry.path(), folder_id, artwork_dir, force) {
            Ok(IndexOutcome::Added) => report.added += 1,
            Ok(IndexOutcome::Updated) => report.updated += 1,
            Ok(IndexOutcome::Skipped) => report.skipped += 1,
            Err(error) => {
                report.failed += 1;
                push_error(
                    &mut report.errors,
                    format!("{}: {}", entry.path().display(), error),
                );
            }
        }
    }

    report.removed = db::prune_missing_files(&transaction, folder_id)?;
    transaction.execute(
        "UPDATE folders SET last_scan_at = ?1 WHERE id = ?2",
        params![db::now_seconds(), folder_id],
    )?;
    transaction.execute(
        "INSERT INTO scan_history
            (folder_id, root_path, started_at, finished_at, added, updated, removed, skipped, failed, status)
         VALUES (?1, ?2, ?3, ?4, ?5, ?6, ?7, ?8, ?9, ?10)",
        params![
            folder_id,
            canonical.to_string_lossy(),
            db::now_seconds() - (started.elapsed().as_secs() as i64),
            db::now_seconds(),
            report.added,
            report.updated,
            report.removed,
            report.skipped,
            report.failed,
            if report.failed == 0 { "ok" } else { "partial" }
        ],
    )?;
    transaction.commit()?;

    report.duration_ms = started.elapsed().as_millis() as u64;
    Ok(report)
}

/// Import an explicit list of audio files (drag & drop / multi-file picker).
pub fn import_files(
    db_path: &Path,
    paths: &[PathBuf],
    artwork_dir: &Path,
) -> CoreResult<LibraryScanReport> {
    let started = Instant::now();
    fs::create_dir_all(artwork_dir)?;
    let mut connection = db::open_database(db_path)?;
    let transaction = connection.transaction()?;

    let mut report = LibraryScanReport {
        root_path: String::new(),
        scanned: 0,
        added: 0,
        updated: 0,
        removed: 0,
        skipped: 0,
        failed: 0,
        duration_ms: 0,
        errors: Vec::new(),
    };

    for path in paths {
        let canonical = match fs::canonicalize(path) {
            Ok(path) => path,
            Err(error) => {
                report.failed += 1;
                push_error(&mut report.errors, format!("{}: {}", path.display(), error));
                continue;
            }
        };
        if format_from_path(&canonical).is_none() {
            report.skipped += 1;
            continue;
        }
        report.scanned += 1;
        let folder_id = db::folder_for_file(&transaction, &canonical)?;
        match index_file(&transaction, &canonical, folder_id, artwork_dir, false) {
            Ok(IndexOutcome::Added) => report.added += 1,
            Ok(IndexOutcome::Updated) => report.updated += 1,
            Ok(IndexOutcome::Skipped) => report.skipped += 1,
            Err(error) => {
                report.failed += 1;
                push_error(
                    &mut report.errors,
                    format!("{}: {}", canonical.display(), error),
                );
            }
        }
    }

    transaction.commit()?;
    report.duration_ms = started.elapsed().as_millis() as u64;
    Ok(report)
}

fn should_descend(entry: &DirEntry) -> bool {
    if !entry.file_type().is_dir() {
        return true;
    }
    let name = entry.file_name().to_string_lossy();
    if name.starts_with('.') {
        return false;
    }
    !matches!(
        name.as_ref(),
        "@eaDir" | "System Volume Information" | "$RECYCLE.BIN" | "node_modules"
    )
}

fn index_file(
    connection: &Connection,
    path: &Path,
    folder_id: i64,
    artwork_dir: &Path,
    force: bool,
) -> CoreResult<IndexOutcome> {
    let metadata = fs::metadata(path)?;
    let file_size = metadata.len() as i64;
    let modified_ms = metadata
        .modified()
        .ok()
        .and_then(|time| time.duration_since(UNIX_EPOCH).ok())
        .map(|duration| duration.as_millis() as i64)
        .unwrap_or_default();
    let path_string = path.to_string_lossy().to_string();

    if !force {
        if let Some((old_size, old_modified)) = db::existing_file_state(connection, &path_string)? {
            if old_size == file_size && old_modified == modified_ms {
                connection.execute(
                    "UPDATE music_files SET last_seen_at = ?1 WHERE path = ?2",
                    params![db::now_seconds(), path_string],
                )?;
                return Ok(IndexOutcome::Skipped);
            }
        }
    }

    let probe = metadata::read_probe(path)?;
    let album_id = db::find_or_create_album(
        connection,
        probe.album.as_deref(),
        probe.album_artist.as_deref().or(probe.artist.as_deref()),
    )?;

    let genre_name = probe.genre.as_deref().and_then(|value| {
        value
            .split(';')
            .map(str::trim)
            .find(|part| !part.is_empty())
    });
    let genre_id = match genre_name {
        Some(name) => Some(db::find_or_create_genre(connection, name)?),
        None => None,
    };

    let (artwork_mime, artwork_cache_path) = match cache_artwork(path, &probe, artwork_dir) {
        Ok(cached) => cached,
        Err(error) => (probe.artwork.first().map(|art| art.mime_type.clone()), {
            let _ = error;
            None
        }),
    };

    let now = db::now_seconds();
    let existing: Option<i64> = connection
        .query_row(
            "SELECT id FROM music_files WHERE path = ?1",
            params![path_string],
            |row| row.get(0),
        )
        .optional()?;

    connection.execute(
        "INSERT INTO music_files (
            folder_id, path, file_name, format_id, file_size, modified_ms,
            title, artist, album, album_artist, genre, year,
            track_number, track_total, disc_number, disc_total,
            duration_ms, bitrate_kbps, sample_rate_hz, bit_depth, channels,
            artwork_count, artwork_mime, artwork_cache_path, album_id, genre_id,
            added_at, updated_at, last_seen_at
        ) VALUES (
            ?1, ?2, ?3, ?4, ?5, ?6, ?7, ?8, ?9, ?10, ?11, ?12, ?13, ?14, ?15, ?16,
            ?17, ?18, ?19, ?20, ?21, ?22, ?23, ?24, ?25, ?26, ?27, ?28, ?29
        )
        ON CONFLICT(path) DO UPDATE SET
            folder_id = excluded.folder_id,
            file_name = excluded.file_name,
            format_id = excluded.format_id,
            file_size = excluded.file_size,
            modified_ms = excluded.modified_ms,
            title = excluded.title,
            artist = excluded.artist,
            album = excluded.album,
            album_artist = excluded.album_artist,
            genre = excluded.genre,
            year = excluded.year,
            track_number = excluded.track_number,
            track_total = excluded.track_total,
            disc_number = excluded.disc_number,
            disc_total = excluded.disc_total,
            duration_ms = excluded.duration_ms,
            bitrate_kbps = excluded.bitrate_kbps,
            sample_rate_hz = excluded.sample_rate_hz,
            bit_depth = excluded.bit_depth,
            channels = excluded.channels,
            artwork_count = excluded.artwork_count,
            artwork_mime = excluded.artwork_mime,
            artwork_cache_path = excluded.artwork_cache_path,
            album_id = excluded.album_id,
            genre_id = excluded.genre_id,
            updated_at = excluded.updated_at,
            last_seen_at = excluded.last_seen_at",
        params![
            folder_id,
            path_string,
            path.file_name()
                .map(|name| name.to_string_lossy().to_string())
                .unwrap_or_default(),
            probe.format_id,
            file_size,
            modified_ms,
            probe.title,
            probe.artist,
            probe.album,
            probe.album_artist,
            probe.genre,
            probe.year,
            probe.track_number,
            probe.track_total,
            probe.disc_number,
            probe.disc_total,
            probe.duration_ms.map(|value| value as i64),
            probe.overall_bitrate_kbps,
            probe.sample_rate_hz,
            probe.bit_depth,
            probe.channels,
            probe.artwork.len() as i64,
            artwork_mime,
            artwork_cache_path,
            album_id,
            genre_id,
            now,
            now,
            now
        ],
    )?;

    let file_id: i64 = connection.query_row(
        "SELECT id FROM music_files WHERE path = ?1",
        params![path_string],
        |row| row.get(0),
    )?;

    connection.execute(
        "DELETE FROM file_artists WHERE file_id = ?1",
        params![file_id],
    )?;
    connection.execute(
        "DELETE FROM file_genres WHERE file_id = ?1",
        params![file_id],
    )?;

    let mut position = 0i64;
    if let Some(artist) = probe.artist.as_deref() {
        for name in split_names(artist) {
            let artist_id = db::find_or_create_artist(connection, &name)?;
            connection.execute(
                "INSERT OR IGNORE INTO file_artists (file_id, artist_id, role, position)
                 VALUES (?1, ?2, 'artist', ?3)",
                params![file_id, artist_id, position],
            )?;
            position += 1;
        }
    }
    if let Some(artist) = probe.album_artist.as_deref() {
        for name in split_names(artist) {
            let artist_id = db::find_or_create_artist(connection, &name)?;
            connection.execute(
                "INSERT OR IGNORE INTO file_artists (file_id, artist_id, role, position)
                 VALUES (?1, ?2, 'album_artist', ?3)",
                params![file_id, artist_id, position],
            )?;
            position += 1;
        }
    }
    if genre_name.is_some() {
        connection.execute(
            "INSERT OR IGNORE INTO file_genres (file_id, genre_id) VALUES (?1, ?2)",
            params![file_id, genre_id.unwrap_or_default()],
        )?;
    }

    if let Some(cover) = connection
        .query_row(
            "SELECT artwork_cache_path FROM music_files WHERE id = ?1",
            params![file_id],
            |row| row.get::<_, Option<String>>(0),
        )
        .optional()?
        .flatten()
    {
        if let Some(album_id) = album_id {
            connection.execute(
                "UPDATE albums SET cover_path = COALESCE(cover_path, ?1) WHERE id = ?2",
                params![cover, album_id],
            )?;
        }
    }

    Ok(if existing.is_some() {
        IndexOutcome::Updated
    } else {
        IndexOutcome::Added
    })
}

fn split_names(value: &str) -> Vec<String> {
    value
        .split(';')
        .flat_map(|part| part.split('/'))
        .map(str::trim)
        .filter(|part| !part.is_empty())
        .map(str::to_string)
        .collect()
}

fn cache_artwork(
    path: &Path,
    probe: &crate::api::AudioProbe,
    artwork_dir: &Path,
) -> CoreResult<(Option<String>, Option<String>)> {
    let Some(first) = probe.artwork.first() else {
        return Ok((None, None));
    };

    let bytes = metadata::write::read_artwork(path, first.index)?;
    if bytes.is_empty() {
        return Ok((Some(first.mime_type.clone()), None));
    }
    let digest = hex(&Sha256::digest(&bytes));
    let extension = if first.mime_type.contains("png") {
        "png"
    } else {
        "jpg"
    };
    fs::create_dir_all(artwork_dir)?;
    let cache_path = artwork_dir.join(format!("{digest}.{extension}"));
    if !cache_path.is_file() {
        fs::write(&cache_path, &bytes)?;
    }
    Ok((
        Some(first.mime_type.clone()),
        Some(cache_path.to_string_lossy().to_string()),
    ))
}

fn hex(bytes: &[u8]) -> String {
    let mut output = String::with_capacity(bytes.len() * 2);
    for byte in bytes {
        output.push_str(&format!("{byte:02x}"));
    }
    output
}

fn push_error(errors: &mut Vec<String>, message: String) {
    if errors.len() < 20 {
        errors.push(message);
    }
}
