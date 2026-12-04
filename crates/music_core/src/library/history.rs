//! Persistent edit history and one-click revert for tag writes.

use std::fs;
use std::path::Path;
use std::time::{SystemTime, UNIX_EPOCH};

use rusqlite::{params, OptionalExtension};

use crate::error::{CoreError, CoreResult};
use crate::transaction;

#[derive(Debug, Clone)]
pub struct EditHistoryRow {
    pub id: i64,
    pub file_path: String,
    pub transaction_id: String,
    pub fields_json: String,
    pub backup_path: Option<String>,
    pub after_sha256: Option<String>,
    pub status: String,
    pub created_at: u64,
}

#[derive(Debug, Clone)]
pub struct HistoryUndoResult {
    pub path: String,
    pub sha256: String,
    pub bytes_written: u64,
}

fn now_seconds() -> u64 {
    SystemTime::now()
        .duration_since(UNIX_EPOCH)
        .map(|duration| duration.as_secs())
        .unwrap_or(0)
}

/// Record a successful tag write. Callers pass the JSON diff list produced by the
/// engine so the history UI can show exactly what changed without re-diffing.
pub fn record_edit(
    db_path: &Path,
    file_path: &str,
    transaction_id: &str,
    after_sha256: &str,
    fields_json: &str,
    backup_path: Option<&str>,
) -> CoreResult<i64> {
    if file_path.trim().is_empty() {
        return Err(CoreError::InvalidArgument(
            "file_path must not be empty".to_string(),
        ));
    }
    let connection = super::db::open_database(db_path)?;
    connection.execute(
        "INSERT INTO edit_history
            (file_path, transaction_id, fields_json, backup_path, created_at, after_sha256, status)
         VALUES (?1, ?2, ?3, ?4, ?5, ?6, 'applied')",
        params![
            file_path,
            transaction_id,
            fields_json,
            backup_path,
            now_seconds(),
            after_sha256,
        ],
    )?;
    Ok(connection.last_insert_rowid())
}

pub fn list_history(
    db_path: &Path,
    file_path: Option<&str>,
    limit: u32,
) -> CoreResult<Vec<EditHistoryRow>> {
    let connection = super::db::open_database(db_path)?;
    let limit = limit.clamp(1, 200) as i64;
    let mut rows = Vec::new();

    if let Some(file_path) = file_path.filter(|value| !value.trim().is_empty()) {
        let mut statement = connection.prepare(
            "SELECT id, file_path, transaction_id, fields_json, backup_path,
                    after_sha256, status, created_at
             FROM edit_history WHERE file_path = ?1
             ORDER BY id DESC LIMIT ?2",
        )?;
        let mapped = statement.query_map(params![file_path, limit], map_row)?;
        for row in mapped {
            rows.push(row?);
        }
    } else {
        let mut statement = connection.prepare(
            "SELECT id, file_path, transaction_id, fields_json, backup_path,
                    after_sha256, status, created_at
             FROM edit_history ORDER BY id DESC LIMIT ?1",
        )?;
        let mapped = statement.query_map(params![limit], map_row)?;
        for row in mapped {
            rows.push(row?);
        }
    }

    Ok(rows)
}

/// Restore the pre-edit backup for one history entry. Refuses when the file has
/// changed since the recorded write, so a stale undo can never clobber new edits.
pub fn undo_edit(db_path: &Path, history_id: i64) -> CoreResult<HistoryUndoResult> {
    let connection = super::db::open_database(db_path)?;
    let (status, file_path, backup_path, after_sha256): (
        String,
        String,
        Option<String>,
        Option<String>,
    ) = connection
        .query_row(
            "SELECT status, file_path, backup_path, after_sha256
                 FROM edit_history WHERE id = ?1",
            params![history_id],
            |row| Ok((row.get(0)?, row.get(1)?, row.get(2)?, row.get(3)?)),
        )
        .optional()?
        .ok_or_else(|| {
            CoreError::InvalidArgument(format!("edit history entry {history_id} was not found"))
        })?;

    if status != "applied" {
        return Err(CoreError::InvalidArgument(format!(
            "edit history entry {history_id} is already {status}"
        )));
    }

    let backup = backup_path
        .as_deref()
        .filter(|value| !value.is_empty())
        .ok_or_else(|| {
            CoreError::InvalidArgument(
                "this edit has no backup, so it cannot be reverted automatically".to_string(),
            )
        })?;
    let backup = Path::new(backup);
    if !backup.is_file() {
        return Err(CoreError::InvalidArgument(format!(
            "the backup for this edit no longer exists: {}",
            backup.display()
        )));
    }

    let target = Path::new(&file_path);
    let current = transaction::file_snapshot(target)?;
    if let Some(expected) = after_sha256.filter(|value| !value.is_empty()) {
        if !expected.eq_ignore_ascii_case(&current.sha256) {
            return Err(CoreError::Conflict(
                "the file changed after this edit; reload the history before undoing".to_string(),
            ));
        }
    }

    let bytes = fs::read(backup)?;
    let report = transaction::replace_bytes_checked(target, &bytes, None, &current)?;
    connection.execute(
        "UPDATE edit_history SET status = 'undone', undone_at = ?1 WHERE id = ?2",
        params![now_seconds(), history_id],
    )?;

    Ok(HistoryUndoResult {
        path: current.path,
        sha256: report.sha256,
        bytes_written: report.bytes_written,
    })
}

fn map_row(row: &rusqlite::Row<'_>) -> rusqlite::Result<EditHistoryRow> {
    Ok(EditHistoryRow {
        id: row.get(0)?,
        file_path: row.get(1)?,
        transaction_id: row.get(2)?,
        fields_json: row.get(3)?,
        backup_path: row.get(4)?,
        after_sha256: row.get(5)?,
        status: row.get(6)?,
        created_at: row.get::<_, i64>(7)? as u64,
    })
}
