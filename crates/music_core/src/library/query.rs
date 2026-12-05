//! Read models and queries used by the Flutter library screens.

use std::path::Path;

use rusqlite::{params, Connection, OptionalExtension};

use crate::error::CoreResult;
use crate::library::db;

#[derive(Debug, Clone)]
pub struct SongRow {
    pub id: i32,
    pub path: String,
    pub file_name: String,
    pub format_id: String,
    pub title: Option<String>,
    pub artist: Option<String>,
    pub album: Option<String>,
    pub album_artist: Option<String>,
    pub genre: Option<String>,
    pub year: Option<u32>,
    pub track_number: Option<u32>,
    pub duration_ms: Option<u32>,
    pub bitrate_kbps: Option<u32>,
    pub sample_rate_hz: Option<u32>,
    pub artwork_path: Option<String>,
    pub is_favorite: bool,
    pub added_at: u64,
    pub updated_at: u64,
}

#[derive(Debug, Clone)]
pub struct SongPage {
    pub total: u32,
    pub items: Vec<SongRow>,
}

#[derive(Debug, Clone)]
pub struct AlbumRow {
    pub id: i32,
    pub title: String,
    pub album_artist: String,
    pub track_count: u32,
    pub year: Option<u32>,
    pub cover_path: Option<String>,
}

#[derive(Debug, Clone)]
pub struct ArtistRow {
    pub id: i32,
    pub name: String,
    pub track_count: u32,
    pub album_count: u32,
}

#[derive(Debug, Clone)]
pub struct GenreRow {
    pub id: i32,
    pub name: String,
    pub track_count: u32,
}

#[derive(Debug, Clone)]
pub struct FolderRow {
    pub id: i32,
    pub path: String,
    pub file_count: u32,
    pub last_scan_at: Option<u64>,
}

#[derive(Debug, Clone)]
pub struct LibraryStats {
    pub track_count: u32,
    pub album_count: u32,
    pub artist_count: u32,
    pub genre_count: u32,
    pub total_bytes: u64,
    pub favorite_count: u32,
    pub last_scan_at: Option<u64>,
}

pub fn songs(
    db_path: &Path,
    search: Option<&str>,
    sort: &str,
    favorite_only: bool,
    folder_prefix: Option<&str>,
    limit: u32,
    offset: u32,
) -> CoreResult<SongPage> {
    let connection = db::open_database(db_path)?;
    let term = search
        .map(str::trim)
        .filter(|value| !value.is_empty())
        .map(|value| format!("%{value}%"));
    let folder = folder_prefix
        .map(str::trim)
        .filter(|value| !value.is_empty())
        .map(|value| value.trim_end_matches(['/', '\\']).to_string());
    let folder_like = folder
        .as_ref()
        .map(|value| format!("{value}{}%", std::path::MAIN_SEPARATOR));
    let order = match sort {
        "artist" => "m.artist COLLATE NOCASE ASC, m.album COLLATE NOCASE, m.track_number",
        "album" => "m.album COLLATE NOCASE ASC, m.track_number, m.title COLLATE NOCASE",
        "added" => "m.added_at DESC, m.file_name COLLATE NOCASE",
        "updated" => "m.updated_at DESC, m.file_name COLLATE NOCASE",
        "year" => "m.year DESC, m.title COLLATE NOCASE",
        "duration" => "m.duration_ms DESC",
        _ => "m.title COLLATE NOCASE ASC, m.file_name COLLATE NOCASE",
    };

    let mut where_sql = String::from(" WHERE 1=1");
    let mut args: Vec<&dyn rusqlite::ToSql> = Vec::new();
    if let Some(term) = &term {
        where_sql.push_str(
            " AND (m.title LIKE ? OR m.artist LIKE ? OR m.album LIKE ? OR m.file_name LIKE ?)",
        );
        for _ in 0..4 {
            args.push(term);
        }
    }
    if let (Some(folder), Some(folder_like)) = (&folder, &folder_like) {
        where_sql.push_str(" AND (m.path = ? OR m.path LIKE ?)");
        args.push(folder);
        args.push(folder_like);
    }
    if favorite_only {
        where_sql.push_str(" AND EXISTS (SELECT 1 FROM favorites f WHERE f.file_id = m.id)");
    }

    let total_sql = format!("SELECT COUNT(*) FROM music_files m{where_sql}");
    let total: i64 = connection.query_row(&total_sql, args.as_slice(), |row| row.get(0))?;

    let sql = format!(
        "SELECT m.id, m.path, m.file_name, m.format_id, m.title, m.artist, m.album,
                m.album_artist, m.genre, m.year, m.track_number, m.duration_ms,
                m.bitrate_kbps, m.sample_rate_hz, m.artwork_cache_path, m.added_at, m.updated_at,
                EXISTS (SELECT 1 FROM favorites f WHERE f.file_id = m.id)
         FROM music_files m
         {where_sql}
         ORDER BY {order}
         LIMIT ? OFFSET ?"
    );

    let mut statement = connection.prepare(&sql)?;
    let limit = limit.clamp(1, 500) as i64;
    let offset = offset as i64;
    args.push(&limit);
    args.push(&offset);
    let mut rows = statement.query(args.as_slice())?;

    let mut items = Vec::new();
    while let Some(row) = rows.next()? {
        items.push(map_song(row)?);
    }

    Ok(SongPage {
        total: total as u32,
        items,
    })
}

pub fn song(db_path: &Path, file_id: i32) -> CoreResult<Option<SongRow>> {
    let connection = db::open_database(db_path)?;
    connection
        .query_row(
            "SELECT m.id, m.path, m.file_name, m.format_id, m.title, m.artist, m.album,
                    m.album_artist, m.genre, m.year, m.track_number, m.duration_ms,
                    m.bitrate_kbps, m.sample_rate_hz, m.artwork_cache_path, m.added_at, m.updated_at,
                    EXISTS (SELECT 1 FROM favorites f WHERE f.file_id = m.id)
             FROM music_files m WHERE m.id = ?1",
            params![file_id],
            map_song,
        )
        .optional()
        .map_err(Into::into)
}

fn map_song(row: &rusqlite::Row<'_>) -> rusqlite::Result<SongRow> {
    Ok(SongRow {
        id: row.get::<_, i64>(0)? as i32,
        path: row.get(1)?,
        file_name: row.get(2)?,
        format_id: row.get(3)?,
        title: row.get(4)?,
        artist: row.get(5)?,
        album: row.get(6)?,
        album_artist: row.get(7)?,
        genre: row.get(8)?,
        year: row.get::<_, Option<i64>>(9)?.map(|value| value as u32),
        track_number: row.get::<_, Option<i64>>(10)?.map(|value| value as u32),
        duration_ms: row.get::<_, Option<i64>>(11)?.map(|value| value as u32),
        bitrate_kbps: row.get::<_, Option<i64>>(12)?.map(|value| value as u32),
        sample_rate_hz: row.get::<_, Option<i64>>(13)?.map(|value| value as u32),
        artwork_path: row.get(14)?,
        added_at: row.get::<_, i64>(15)? as u64,
        updated_at: row.get::<_, i64>(16)? as u64,
        is_favorite: row.get::<_, i64>(17)? != 0,
    })
}

pub fn albums(db_path: &Path) -> CoreResult<Vec<AlbumRow>> {
    let connection = db::open_database(db_path)?;
    let mut statement = connection.prepare(
        "SELECT a.id, a.title, a.album_artist, COUNT(m.id), MAX(m.year), a.cover_path
         FROM albums a
         JOIN music_files m ON m.album_id = a.id
         GROUP BY a.id
         ORDER BY a.title COLLATE NOCASE ASC",
    )?;
    let rows = statement
        .query_map([], |row| {
            Ok(AlbumRow {
                id: row.get::<_, i64>(0)? as i32,
                title: row.get(1)?,
                album_artist: row.get(2)?,
                track_count: row.get::<_, i64>(3)? as u32,
                year: row.get::<_, Option<i64>>(4)?.map(|value| value as u32),
                cover_path: row.get(5)?,
            })
        })?
        .collect::<Result<Vec<_>, _>>()?;
    Ok(rows)
}

pub fn artists(db_path: &Path) -> CoreResult<Vec<ArtistRow>> {
    let connection = db::open_database(db_path)?;
    let mut statement = connection.prepare(
        "SELECT a.id, a.name,
                COUNT(DISTINCT fa.file_id) AS tracks,
                COUNT(DISTINCT m.album_id) AS albums
         FROM artists a
         JOIN file_artists fa ON fa.artist_id = a.id
         JOIN music_files m ON m.id = fa.file_id
         GROUP BY a.id
         ORDER BY a.name COLLATE NOCASE ASC",
    )?;
    let rows = statement
        .query_map([], |row| {
            Ok(ArtistRow {
                id: row.get::<_, i64>(0)? as i32,
                name: row.get(1)?,
                track_count: row.get::<_, i64>(2)? as u32,
                album_count: row.get::<_, i64>(3)? as u32,
            })
        })?
        .collect::<Result<Vec<_>, _>>()?;
    Ok(rows)
}

pub fn genres(db_path: &Path) -> CoreResult<Vec<GenreRow>> {
    let connection = db::open_database(db_path)?;
    let mut statement = connection.prepare(
        "SELECT g.id, g.name, COUNT(DISTINCT fg.file_id)
         FROM genres g
         JOIN file_genres fg ON fg.genre_id = g.id
         GROUP BY g.id
         ORDER BY g.name COLLATE NOCASE ASC",
    )?;
    let rows = statement
        .query_map([], |row| {
            Ok(GenreRow {
                id: row.get::<_, i64>(0)? as i32,
                name: row.get(1)?,
                track_count: row.get::<_, i64>(2)? as u32,
            })
        })?
        .collect::<Result<Vec<_>, _>>()?;
    Ok(rows)
}

pub fn folders(db_path: &Path) -> CoreResult<Vec<FolderRow>> {
    let connection = db::open_database(db_path)?;
    let mut statement = connection.prepare(
        "SELECT f.id, f.path, COUNT(m.id), f.last_scan_at
         FROM folders f
         LEFT JOIN music_files m ON m.folder_id = f.id
         GROUP BY f.id
         ORDER BY f.path COLLATE NOCASE ASC",
    )?;
    let rows = statement
        .query_map([], |row| {
            Ok(FolderRow {
                id: row.get::<_, i64>(0)? as i32,
                path: row.get(1)?,
                file_count: row.get::<_, i64>(2)? as u32,
                last_scan_at: row.get::<_, Option<i64>>(3)?.map(|value| value as u64),
            })
        })?
        .collect::<Result<Vec<_>, _>>()?;
    Ok(rows)
}

pub fn stats(db_path: &Path) -> CoreResult<LibraryStats> {
    let connection = db::open_database(db_path)?;
    let track_count = count(&connection, "SELECT COUNT(*) FROM music_files")?;
    let album_count = count(&connection, "SELECT COUNT(*) FROM albums")?;
    let artist_count = count(&connection, "SELECT COUNT(*) FROM artists")?;
    let genre_count = count(&connection, "SELECT COUNT(*) FROM genres")?;
    let favorite_count = count(&connection, "SELECT COUNT(*) FROM favorites")?;
    let total_bytes: i64 = connection.query_row(
        "SELECT COALESCE(SUM(file_size), 0) FROM music_files",
        [],
        |row| row.get(0),
    )?;
    let last_scan_at: Option<i64> =
        connection.query_row("SELECT MAX(last_scan_at) FROM folders", [], |row| {
            row.get(0)
        })?;
    Ok(LibraryStats {
        track_count,
        album_count,
        artist_count,
        genre_count,
        total_bytes: total_bytes.max(0) as u64,
        favorite_count,
        last_scan_at: last_scan_at.map(|value| value as u64),
    })
}

fn count(connection: &Connection, sql: &str) -> CoreResult<u32> {
    let value: i64 = connection.query_row(sql, [], |row| row.get(0))?;
    Ok(value as u32)
}

pub fn album_tracks(db_path: &Path, album_id: i32) -> CoreResult<Vec<SongRow>> {
    let connection = db::open_database(db_path)?;
    let mut statement = connection.prepare(
        "SELECT m.id, m.path, m.file_name, m.format_id, m.title, m.artist, m.album,
                m.album_artist, m.genre, m.year, m.track_number, m.duration_ms,
                m.bitrate_kbps, m.sample_rate_hz, m.artwork_cache_path, m.added_at, m.updated_at,
                EXISTS (SELECT 1 FROM favorites f WHERE f.file_id = m.id)
         FROM music_files m
         WHERE m.album_id = ?1
         ORDER BY m.disc_number, m.track_number, m.title COLLATE NOCASE",
    )?;
    let rows = statement
        .query_map(params![album_id as i64], |row| map_song(row))?
        .collect::<Result<Vec<_>, _>>()?;
    Ok(rows)
}

pub fn set_favorite(db_path: &Path, file_id: i32, favorite: bool) -> CoreResult<bool> {
    let connection = db::open_database(db_path)?;
    if favorite {
        connection.execute(
            "INSERT OR IGNORE INTO favorites (file_id, created_at) VALUES (?1, ?2)",
            params![file_id as i64, db::now_seconds()],
        )?;
    } else {
        connection.execute(
            "DELETE FROM favorites WHERE file_id = ?1",
            params![file_id as i64],
        )?;
    }
    let exists: Option<i64> = connection
        .query_row(
            "SELECT 1 FROM favorites WHERE file_id = ?1",
            params![file_id as i64],
            |row| row.get(0),
        )
        .optional()?;
    Ok(exists.is_some())
}

pub fn remove_folder(db_path: &Path, folder_id: i32) -> CoreResult<bool> {
    let connection = db::open_database(db_path)?;
    let removed = connection.execute(
        "DELETE FROM folders WHERE id = ?1",
        params![folder_id as i64],
    )?;
    Ok(removed > 0)
}

/// Reads a non-expired cached provider payload.
pub fn cache_get(db_path: &Path, cache_key: &str) -> CoreResult<Option<String>> {
    let connection = db::open_database(db_path)?;
    let payload: Option<String> = connection
        .query_row(
            "SELECT payload FROM online_cache
             WHERE cache_key = ?1 AND (expires_at IS NULL OR expires_at > ?2)",
            params![cache_key, db::now_seconds() as i64],
            |row| row.get(0),
        )
        .optional()?;
    Ok(payload)
}

/// Stores a provider payload. A `ttl_seconds` of 0 means "never expires".
pub fn cache_put(
    db_path: &Path,
    cache_key: &str,
    payload: &str,
    ttl_seconds: u64,
) -> CoreResult<()> {
    let connection = db::open_database(db_path)?;
    let now = db::now_seconds() as i64;
    let expires_at = if ttl_seconds == 0 {
        None
    } else {
        Some(now + ttl_seconds as i64)
    };
    connection.execute(
        "INSERT INTO online_cache (cache_key, payload, fetched_at, expires_at)
         VALUES (?1, ?2, ?3, ?4)
         ON CONFLICT(cache_key) DO UPDATE SET
            payload = excluded.payload,
            fetched_at = excluded.fetched_at,
            expires_at = excluded.expires_at",
        params![cache_key, payload, now, expires_at],
    )?;
    Ok(())
}

/// Deletes cached entries whose key starts with `prefix`.
pub fn cache_clear(db_path: &Path, prefix: &str) -> CoreResult<u64> {
    let connection = db::open_database(db_path)?;
    let removed = connection.execute(
        "DELETE FROM online_cache WHERE cache_key LIKE ?1 || '%'",
        params![prefix],
    )?;
    Ok(removed as u64)
}
