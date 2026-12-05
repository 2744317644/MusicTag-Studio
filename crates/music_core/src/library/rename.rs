//! Template-driven file renaming and move operations.
//!
//! Renaming is deliberately separate from tag writing: the audio bytes never
//! change. Every move is followed by a database update and a `rename_history`
//! row, and an existing target is never overwritten.

use std::collections::HashMap;
use std::fs;
use std::io::ErrorKind;
use std::path::{Path, PathBuf};
use std::time::{SystemTime, UNIX_EPOCH};

use rusqlite::{params, OptionalExtension};

use crate::api::{RenameHistoryEntry, RenamePlan, RenamePlanItem, RenameReport, RenameResultItem};
use crate::error::{CoreError, CoreResult};
use crate::library::db;
use crate::metadata::read_probe;

const WINDOWS_RESERVED: [&str; 22] = [
    "CON", "PRN", "AUX", "NUL", "COM1", "COM2", "COM3", "COM4", "COM5", "COM6", "COM7", "COM8",
    "COM9", "LPT1", "LPT2", "LPT3", "LPT4", "LPT5", "LPT6", "LPT7", "LPT8", "LPT9",
];

#[derive(Debug, Clone)]
pub struct TemplateFields {
    title: String,
    artist: String,
    album: String,
    album_artist: String,
    genre: String,
    composer: String,
    comment: String,
    year: String,
    track: String,
    track_total: String,
    disc: String,
    disc_total: String,
    isrc: String,
    bpm: String,
    filename: String,
    extension: String,
}

fn now_seconds() -> i64 {
    SystemTime::now()
        .duration_since(UNIX_EPOCH)
        .map(|duration| duration.as_secs() as i64)
        .unwrap_or_default()
}

fn non_empty(value: Option<&str>, fallback: &str) -> String {
    value
        .map(str::trim)
        .filter(|value| !value.is_empty())
        .unwrap_or(fallback)
        .to_string()
}

fn fields_from_probe(path: &Path, probe: &crate::api::AudioProbe) -> CoreResult<TemplateFields> {
    let stem = path
        .file_stem()
        .map(|value| value.to_string_lossy().to_string())
        .filter(|value| !value.trim().is_empty())
        .ok_or_else(|| {
            CoreError::InvalidArgument("the source file has no file name".to_string())
        })?;
    let extension = path
        .extension()
        .map(|value| value.to_string_lossy().to_string())
        .filter(|value| !value.is_empty())
        .ok_or_else(|| {
            CoreError::UnsupportedFormat("the source file has no extension".to_string())
        })?;

    let artist = non_empty(probe.artist.as_deref(), "Unknown Artist");
    let album = non_empty(probe.album.as_deref(), "Unknown Album");

    Ok(TemplateFields {
        title: non_empty(probe.title.as_deref(), &stem),
        album_artist: non_empty(probe.album_artist.as_deref(), &artist),
        artist,
        album,
        genre: probe.genre.clone().unwrap_or_default(),
        composer: probe.composer.clone().unwrap_or_default(),
        comment: probe.comment.clone().unwrap_or_default(),
        year: probe
            .year
            .map(|value| value.to_string())
            .unwrap_or_default(),
        track: probe
            .track_number
            .map(|value| value.to_string())
            .unwrap_or_default(),
        track_total: probe
            .track_total
            .map(|value| value.to_string())
            .unwrap_or_default(),
        disc: probe
            .disc_number
            .map(|value| value.to_string())
            .unwrap_or_default(),
        disc_total: probe
            .disc_total
            .map(|value| value.to_string())
            .unwrap_or_default(),
        isrc: probe.isrc.clone().unwrap_or_default(),
        bpm: probe.bpm.map(|value| value.to_string()).unwrap_or_default(),
        filename: stem,
        extension,
    })
}

fn token_value(fields: &TemplateFields, token: &str) -> Option<String> {
    let value = match token.to_ascii_lowercase().as_str() {
        "title" => fields.title.clone(),
        "artist" => fields.artist.clone(),
        "album" => fields.album.clone(),
        "albumartist" | "album_artist" => fields.album_artist.clone(),
        "genre" => fields.genre.clone(),
        "composer" => fields.composer.clone(),
        "comment" => fields.comment.clone(),
        "year" => fields.year.clone(),
        "track" => fields.track.clone(),
        "track2" => pad_number(&fields.track, 2),
        "tracktotal" | "track_total" => fields.track_total.clone(),
        "disc" => fields.disc.clone(),
        "disc2" => pad_number(&fields.disc, 2),
        "disctotal" | "disc_total" => fields.disc_total.clone(),
        "isrc" => fields.isrc.clone(),
        "bpm" => fields.bpm.clone(),
        "filename" => fields.filename.clone(),
        "ext" => fields.extension.clone(),
        _ => return None,
    };
    Some(sanitize_token_value(&value))
}

fn sanitize_token_value(value: &str) -> String {
    value
        .chars()
        .map(|character| match character {
            '<' | '>' | ':' | '"' | '|' | '?' | '*' | '/' | '\\' => '_',
            value if value.is_control() => '_',
            value => value,
        })
        .collect::<String>()
        .trim()
        .to_string()
}

fn pad_number(value: &str, width: usize) -> String {
    if value.is_empty() {
        String::new()
    } else {
        format!("{value:0>width$}")
    }
}

/// Render a template using `%field%` tokens. `%` can be escaped as `%%`.
/// Unknown tokens are rejected instead of silently producing an empty path.
pub fn render_template(template: &str, fields: &TemplateFields) -> CoreResult<String> {
    if template.trim().is_empty() {
        return Err(CoreError::InvalidArgument(
            "rename template must not be empty".to_string(),
        ));
    }

    let mut output = String::with_capacity(template.len() + 16);
    let mut chars = template.chars().peekable();
    while let Some(character) = chars.next() {
        if character != '%' {
            output.push(character);
            continue;
        }
        if chars.peek() == Some(&'%') {
            chars.next();
            output.push('%');
            continue;
        }
        let mut token = String::new();
        let mut closed = false;
        for next in chars.by_ref() {
            if next == '%' {
                closed = true;
                break;
            }
            token.push(next);
        }
        if !closed {
            return Err(CoreError::InvalidArgument(
                "rename template has an unclosed % token".to_string(),
            ));
        }
        if token.is_empty() {
            return Err(CoreError::InvalidArgument(
                "rename template has an empty %% token".to_string(),
            ));
        }
        let value = token_value(fields, &token).ok_or_else(|| {
            CoreError::InvalidArgument(format!(
                "unknown rename token %{token}%; supported tokens: title, artist, album, albumartist, genre, composer, comment, year, track, track2, tracktotal, disc, disc2, disctotal, isrc, bpm, filename, ext"
            ))
        })?;
        output.push_str(&value);
    }

    Ok(output)
}

/// Turn a rendered template into a safe relative path.
pub fn render_relative_path(template: &str, fields: &TemplateFields) -> CoreResult<String> {
    let rendered = render_template(template, fields)?;
    let normalized = rendered.replace('\\', "/");
    let mut segments = Vec::new();

    for raw in normalized.split('/') {
        let raw = raw.trim();
        if raw.is_empty() || raw == "." {
            continue;
        }
        if raw == ".." {
            return Err(CoreError::InvalidArgument(
                "rename template must not contain '..' path segments".to_string(),
            ));
        }
        let segment = sanitize_segment(raw)?;
        if !segment.is_empty() {
            segments.push(segment);
        }
    }

    if segments.is_empty() {
        return Err(CoreError::InvalidArgument(
            "rename template produced an empty file name".to_string(),
        ));
    }

    let mut relative = segments.join("/");
    let uses_extension_token = template.to_ascii_lowercase().contains("%ext%");
    if !uses_extension_token && !relative.ends_with(&format!(".{}", fields.extension)) {
        relative.push('.');
        relative.push_str(&fields.extension);
    }
    if relative.chars().count() > 240 {
        return Err(CoreError::InvalidArgument(
            "rename target is longer than 240 characters".to_string(),
        ));
    }
    Ok(relative)
}

fn sanitize_segment(raw: &str) -> CoreResult<String> {
    let mut cleaned = String::with_capacity(raw.len());
    for character in raw.chars() {
        let replacement = match character {
            '<' | '>' | ':' | '"' | '|' | '?' | '*' => '_',
            '/' | '\\' => '_',
            value if value.is_control() => '_',
            value => value,
        };
        cleaned.push(replacement);
    }

    let cleaned = cleaned.trim().trim_end_matches(['.', ' ']).trim();
    if cleaned.is_empty() {
        return Ok(String::new());
    }

    let mut segment: String = cleaned.chars().take(120).collect();
    // A segment ending with a space or dot is invalid on Windows.
    segment = segment.trim_end_matches([' ', '.']).to_string();
    if segment.is_empty() {
        return Ok(String::new());
    }

    let stem_upper = segment
        .split('.')
        .next()
        .unwrap_or_default()
        .to_ascii_uppercase();
    if WINDOWS_RESERVED.contains(&stem_upper.as_str()) {
        segment.insert(0, '_');
    }
    Ok(segment)
}

fn target_root_for(source: &Path, target_root: Option<&str>) -> CoreResult<PathBuf> {
    match target_root.map(str::trim).filter(|value| !value.is_empty()) {
        Some(root) => {
            let root = PathBuf::from(root);
            if !root.is_absolute() {
                return Err(CoreError::InvalidArgument(
                    "target folder must be an absolute path".to_string(),
                ));
            }
            Ok(root)
        }
        None => source
            .parent()
            .map(Path::to_path_buf)
            .ok_or_else(|| CoreError::InvalidArgument("source has no parent folder".to_string())),
    }
}

fn path_key(path: &Path) -> String {
    path_text(path).replace('/', "\\").to_lowercase()
}

fn path_text(path: &Path) -> String {
    let text = path.to_string_lossy();
    if let Some(rest) = text.strip_prefix(r"\\?\UNC\") {
        format!(r"\\{rest}")
    } else {
        text.strip_prefix(r"\\?\").unwrap_or(&text).to_string()
    }
}

fn build_target(source: &Path, template: &str, target_root: Option<&str>) -> CoreResult<PathBuf> {
    let probe = read_probe(source)?;
    let fields = fields_from_probe(source, &probe)?;
    let relative = render_relative_path(template, &fields)?;
    let root = target_root_for(source, target_root)?;
    Ok(root.join(relative.replace('/', std::path::MAIN_SEPARATOR_STR)))
}

fn query_song_path(connection: &rusqlite::Connection, file_id: i32) -> CoreResult<Option<String>> {
    connection
        .query_row(
            "SELECT path FROM music_files WHERE id = ?1",
            params![file_id],
            |row| row.get(0),
        )
        .optional()
        .map_err(Into::into)
}

fn plan_item(
    file_id: i32,
    source_path: Option<String>,
    template: &str,
    target_root: Option<&str>,
    seen: &mut HashMap<String, i32>,
) -> RenamePlanItem {
    let Some(source_path) = source_path else {
        return RenamePlanItem {
            file_id,
            source_path: String::new(),
            target_path: String::new(),
            status: "error".to_string(),
            error: Some("file is not in the library index".to_string()),
        };
    };
    let source = Path::new(&source_path);
    if !source.is_file() {
        return RenamePlanItem {
            file_id,
            source_path,
            target_path: String::new(),
            status: "error".to_string(),
            error: Some("file is missing on disk".to_string()),
        };
    }

    let target = match build_target(source, template, target_root) {
        Ok(target) => target,
        Err(error) => {
            return RenamePlanItem {
                file_id,
                source_path,
                target_path: String::new(),
                status: "error".to_string(),
                error: Some(error.to_api_string()),
            }
        }
    };

    if path_key(&target) == path_key(source) {
        return RenamePlanItem {
            file_id,
            source_path,
            target_path: path_text(&target),
            status: "unchanged".to_string(),
            error: None,
        };
    }

    if let Some(other) = seen.insert(path_key(&target), file_id) {
        return RenamePlanItem {
            file_id,
            source_path,
            target_path: path_text(&target),
            status: "conflict".to_string(),
            error: Some(format!(
                "another selected file (#{other}) resolves to the same target"
            )),
        };
    }

    if target.exists() {
        return RenamePlanItem {
            file_id,
            source_path,
            target_path: path_text(&target),
            status: "conflict".to_string(),
            error: Some("target already exists".to_string()),
        };
    }

    RenamePlanItem {
        file_id,
        source_path,
        target_path: path_text(&target),
        status: "ready".to_string(),
        error: None,
    }
}

pub fn plan(
    db_path: &Path,
    file_ids: &[i32],
    template: &str,
    target_root: Option<&str>,
) -> CoreResult<RenamePlan> {
    if file_ids.is_empty() {
        return Err(CoreError::InvalidArgument(
            "select at least one file to rename".to_string(),
        ));
    }
    let connection = db::open_database(db_path)?;
    let mut seen = HashMap::new();
    let mut items = Vec::with_capacity(file_ids.len());
    for file_id in file_ids {
        let source = query_song_path(&connection, *file_id)?;
        items.push(plan_item(
            *file_id,
            source,
            template,
            target_root,
            &mut seen,
        ));
    }

    let ready = items.iter().filter(|item| item.status == "ready").count() as u32;
    let unchanged = items
        .iter()
        .filter(|item| item.status == "unchanged")
        .count() as u32;
    let conflicts = items
        .iter()
        .filter(|item| item.status == "conflict")
        .count() as u32;
    let errors = items.iter().filter(|item| item.status == "error").count() as u32;

    Ok(RenamePlan {
        template: template.to_string(),
        target_root: target_root.unwrap_or_default().to_string(),
        items,
        ready,
        unchanged,
        conflicts,
        errors,
    })
}

/// Move one file without ever overwriting an existing target. Cross-device
/// moves copy to a temporary file first and only remove the source afterwards.
fn move_file(source: &Path, target: &Path) -> CoreResult<()> {
    if target.exists() {
        return Err(CoreError::Conflict(format!(
            "target already exists: {}",
            target.display()
        )));
    }
    if let Some(parent) = target.parent() {
        fs::create_dir_all(parent)?;
    }

    match fs::rename(source, target) {
        Ok(()) => Ok(()),
        Err(error) if is_cross_device(&error) => {
            let temp = target.with_extension(format!(
                "{}.musictag-tmp",
                target
                    .extension()
                    .map(|value| value.to_string_lossy().to_string())
                    .unwrap_or_else(|| "bin".to_string())
            ));
            if temp.exists() {
                fs::remove_file(&temp)?;
            }
            fs::copy(source, &temp)?;
            let copied = fs::metadata(&temp)?.len();
            let original = fs::metadata(source)?.len();
            if copied != original {
                let _ = fs::remove_file(&temp);
                return Err(CoreError::Io(std::io::Error::other(format!(
                    "cross-device copy size mismatch: {} != {}",
                    copied, original
                ))));
            }
            fs::rename(&temp, target)?;
            fs::remove_file(source)?;
            Ok(())
        }
        Err(error) => Err(error.into()),
    }
}

fn is_cross_device(error: &std::io::Error) -> bool {
    matches!(error.kind(), ErrorKind::CrossesDevices)
        || matches!(error.raw_os_error(), Some(17) | Some(18))
}

fn update_music_file_path(
    connection: &rusqlite::Connection,
    file_id: i32,
    target: &Path,
) -> CoreResult<()> {
    let parent = target
        .parent()
        .ok_or_else(|| CoreError::InvalidArgument("target has no parent folder".to_string()))?;
    let parent_text = path_text(parent);
    let folder_id = db::upsert_folder(connection, &parent_text)?;
    let file_name = target
        .file_name()
        .map(|value| value.to_string_lossy().to_string())
        .ok_or_else(|| CoreError::InvalidArgument("target has no file name".to_string()))?;
    connection.execute(
        "UPDATE music_files
         SET path = ?1, file_name = ?2, folder_id = ?3, updated_at = ?4
         WHERE id = ?5",
        params![
            path_text(target),
            file_name,
            folder_id,
            now_seconds(),
            file_id
        ],
    )?;
    Ok(())
}

fn record_rename(
    connection: &rusqlite::Connection,
    file_id: i32,
    old_path: &Path,
    new_path: &Path,
) -> CoreResult<i64> {
    connection.execute(
        "INSERT INTO rename_history (file_id, old_path, new_path, created_at, status)
         VALUES (?1, ?2, ?3, ?4, 'applied')",
        params![
            file_id,
            path_text(old_path),
            path_text(new_path),
            now_seconds()
        ],
    )?;
    Ok(connection.last_insert_rowid())
}

pub fn apply(
    db_path: &Path,
    file_ids: &[i32],
    template: &str,
    target_root: Option<&str>,
) -> CoreResult<RenameReport> {
    let planned = plan(db_path, file_ids, template, target_root)?;
    let mut connection = db::open_database(db_path)?;
    let mut items = Vec::with_capacity(planned.items.len());
    let mut renamed = 0u32;
    let mut unchanged = 0u32;
    let mut failed = 0u32;

    for item in planned.items {
        if item.status == "unchanged" {
            unchanged += 1;
            items.push(RenameResultItem {
                file_id: item.file_id,
                source_path: item.source_path,
                target_path: item.target_path,
                success: true,
                error: None,
                history_id: None,
            });
            continue;
        }
        if item.status != "ready" {
            failed += 1;
            items.push(RenameResultItem {
                file_id: item.file_id,
                source_path: item.source_path,
                target_path: item.target_path,
                success: false,
                error: item.error,
                history_id: None,
            });
            continue;
        }

        let source = PathBuf::from(&item.source_path);
        let target = PathBuf::from(&item.target_path);
        if let Err(error) = move_file(&source, &target) {
            failed += 1;
            items.push(RenameResultItem {
                file_id: item.file_id,
                source_path: item.source_path,
                target_path: item.target_path,
                success: false,
                error: Some(error.to_api_string()),
                history_id: None,
            });
            continue;
        }

        let canonical = fs::canonicalize(&target).unwrap_or_else(|_| target.clone());
        let history = (|| -> CoreResult<i64> {
            let transaction = connection.transaction()?;
            update_music_file_path(&transaction, item.file_id, &canonical)?;
            let history = record_rename(&transaction, item.file_id, &source, &canonical)?;
            transaction.commit()?;
            Ok(history)
        })();

        match history {
            Ok(history_id) => {
                renamed += 1;
                items.push(RenameResultItem {
                    file_id: item.file_id,
                    source_path: item.source_path,
                    target_path: path_text(&canonical),
                    success: true,
                    error: None,
                    history_id: Some(history_id),
                });
            }
            Err(error) => {
                // The database refused the new path. Put the file back so the
                // index and disk stay consistent.
                let restored = move_file(&canonical, &source);
                failed += 1;
                items.push(RenameResultItem {
                    file_id: item.file_id,
                    source_path: item.source_path,
                    target_path: path_text(&canonical),
                    success: false,
                    error: Some(match restored {
                        Ok(()) => error.to_api_string(),
                        Err(restore_error) => format!(
                            "{}; rollback also failed: {}",
                            error.to_api_string(),
                            restore_error.to_api_string()
                        ),
                    }),
                    history_id: None,
                });
            }
        }
    }

    Ok(RenameReport {
        dry_run: false,
        requested: file_ids.len() as u32,
        renamed,
        unchanged,
        failed,
        items,
    })
}

fn history_from_row(row: &rusqlite::Row<'_>) -> rusqlite::Result<RenameHistoryEntry> {
    Ok(RenameHistoryEntry {
        id: row.get(0)?,
        file_id: row.get(1)?,
        old_path: row.get(2)?,
        new_path: row.get(3)?,
        created_at: row.get::<_, i64>(4)? as u64,
        status: row.get(5)?,
    })
}

pub fn list_history(db_path: &Path, limit: u32) -> CoreResult<Vec<RenameHistoryEntry>> {
    let connection = db::open_database(db_path)?;
    let limit = limit.clamp(1, 200) as i64;
    let mut statement = connection.prepare(
        "SELECT id, file_id, old_path, new_path, created_at, status
         FROM rename_history ORDER BY id DESC LIMIT ?1",
    )?;
    let mapped = statement.query_map(params![limit], history_from_row)?;
    let mut rows = Vec::new();
    for row in mapped {
        rows.push(row?);
    }
    Ok(rows)
}

pub fn undo(db_path: &Path, history_id: i64) -> CoreResult<RenameHistoryEntry> {
    let mut connection = db::open_database(db_path)?;
    let (file_id, old_path, new_path, status): (Option<i32>, String, String, String) = connection
        .query_row(
            "SELECT file_id, old_path, new_path, status FROM rename_history WHERE id = ?1",
            params![history_id],
            |row| Ok((row.get(0)?, row.get(1)?, row.get(2)?, row.get(3)?)),
        )
        .optional()?
        .ok_or_else(|| {
            CoreError::InvalidArgument(format!("rename history entry {history_id} was not found"))
        })?;

    if status != "applied" {
        return Err(CoreError::InvalidArgument(format!(
            "rename history entry {history_id} is already {status}"
        )));
    }
    let old = PathBuf::from(&old_path);
    let new = PathBuf::from(&new_path);
    if !new.is_file() {
        return Err(CoreError::InvalidArgument(format!(
            "the renamed file no longer exists: {}",
            new.display()
        )));
    }
    if old.exists() {
        return Err(CoreError::Conflict(format!(
            "the original path is already occupied: {}",
            old.display()
        )));
    }

    move_file(&new, &old)?;
    let canonical = fs::canonicalize(&old).unwrap_or_else(|_| old.clone());
    let transaction = connection.transaction()?;
    if let Some(file_id) = file_id {
        update_music_file_path(&transaction, file_id, &canonical)?;
    }
    transaction.execute(
        "UPDATE rename_history SET status = 'undone', undone_at = ?1 WHERE id = ?2",
        params![now_seconds(), history_id],
    )?;
    transaction.commit()?;

    Ok(RenameHistoryEntry {
        id: history_id,
        file_id,
        old_path,
        new_path,
        created_at: 0,
        status: "undone".to_string(),
    })
}

#[cfg(test)]
mod tests {
    use super::*;

    fn fields() -> TemplateFields {
        TemplateFields {
            title: "Moonlit Garden".to_string(),
            artist: "Lin Yue".to_string(),
            album: "Night".to_string(),
            album_artist: "Lin Yue".to_string(),
            genre: "Ambient".to_string(),
            composer: String::new(),
            comment: String::new(),
            year: "2026".to_string(),
            track: "3".to_string(),
            track_total: "10".to_string(),
            disc: "1".to_string(),
            disc_total: "1".to_string(),
            isrc: String::new(),
            bpm: "72".to_string(),
            filename: "old".to_string(),
            extension: "flac".to_string(),
        }
    }

    #[test]
    fn renders_tokens_and_pads_numbers() {
        let rendered = render_template("%track2% - %title% (%year%)", &fields()).expect("render");
        assert_eq!(rendered, "03 - Moonlit Garden (2026)");
        let path = render_relative_path("%artist%/%album%/%track2% - %title%", &fields())
            .expect("relative");
        assert_eq!(path, "Lin Yue/Night/03 - Moonlit Garden.flac");
    }

    #[test]
    fn unknown_tokens_are_rejected() {
        let error = render_template("%nope%", &fields()).expect_err("must fail");
        assert!(error.to_api_string().contains("E_INVALID_ARGUMENT"));
        assert!(error.to_api_string().contains("unknown rename token"));
    }

    #[test]
    fn sanitizes_illegal_characters_and_parent_segments() {
        let mut values = fields();
        values.title = "AC/DC: Live?".to_string();
        let path = render_relative_path("%artist% - %title%", &values).expect("relative");
        assert_eq!(path, "Lin Yue - AC_DC_ Live_.flac");
        assert!(render_relative_path("../%title%", &values).is_err());
        assert!(render_relative_path("%title%", &values)
            .expect("relative")
            .ends_with(".flac"));
    }

    #[test]
    fn reserved_windows_names_are_prefixed() {
        let mut values = fields();
        values.title = "CON".to_string();
        let path = render_relative_path("%title%", &values).expect("relative");
        assert_eq!(path, "_CON.flac");
    }
}
