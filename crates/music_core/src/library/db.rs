//! SQLite schema, migrations and small shared helpers for the library index.

use std::fs;
use std::path::Path;
use std::time::{SystemTime, UNIX_EPOCH};

use rusqlite::{params, Connection, OptionalExtension};

use crate::error::{CoreError, CoreResult};

pub const SCHEMA_VERSION: i64 = 3;

/// Open (or create) the library database and apply pending migrations.
pub fn open_database(db_path: &Path) -> CoreResult<Connection> {
    if let Some(parent) = db_path.parent() {
        fs::create_dir_all(parent)?;
    }

    let connection = Connection::open(db_path)?;
    connection.busy_timeout(std::time::Duration::from_secs(5))?;
    connection.pragma_update(None, "foreign_keys", "ON")?;
    connection.pragma_update(None, "journal_mode", "WAL")?;
    connection.pragma_update(None, "synchronous", "NORMAL")?;
    migrate(&connection)?;
    Ok(connection)
}

fn migrate(connection: &Connection) -> CoreResult<()> {
    let version: i64 = connection.query_row("PRAGMA user_version", [], |row| row.get(0))?;

    if version > SCHEMA_VERSION {
        return Err(CoreError::Database(format!(
            "database schema version {version} is newer than this app supports ({SCHEMA_VERSION})"
        )));
    }

    if version < 1 {
        connection.execute_batch(SCHEMA_V1)?;
        connection.pragma_update(None, "user_version", 1)?;
    }

    if version < 2 {
        connection.execute_batch(SCHEMA_V2)?;
        connection.pragma_update(None, "user_version", 2)?;
    }

    if version < 3 {
        connection.execute_batch(SCHEMA_V3)?;
        connection.pragma_update(None, "user_version", 3)?;
    }

    Ok(())
}

const SCHEMA_V3: &str = r#"
CREATE TABLE IF NOT EXISTS rename_history (
    id         INTEGER PRIMARY KEY AUTOINCREMENT,
    file_id    INTEGER REFERENCES music_files(id) ON DELETE SET NULL,
    old_path   TEXT NOT NULL,
    new_path   TEXT NOT NULL,
    created_at INTEGER NOT NULL,
    status     TEXT NOT NULL DEFAULT 'applied',
    undone_at  INTEGER
);

CREATE INDEX IF NOT EXISTS idx_rename_history_created ON rename_history(created_at DESC);
"#;

const SCHEMA_V2: &str = r#"
ALTER TABLE edit_history ADD COLUMN after_sha256 TEXT;
ALTER TABLE edit_history ADD COLUMN status TEXT NOT NULL DEFAULT 'applied';
ALTER TABLE edit_history ADD COLUMN undone_at INTEGER;
"#;

const SCHEMA_V1: &str = r#"
CREATE TABLE IF NOT EXISTS folders (
    id           INTEGER PRIMARY KEY AUTOINCREMENT,
    path         TEXT NOT NULL UNIQUE,
    last_scan_at INTEGER,
    created_at   INTEGER NOT NULL
);

CREATE TABLE IF NOT EXISTS albums (
    id           INTEGER PRIMARY KEY AUTOINCREMENT,
    title        TEXT NOT NULL,
    album_artist TEXT NOT NULL DEFAULT '',
    cover_path   TEXT,
    created_at   INTEGER NOT NULL,
    UNIQUE (title, album_artist)
);

CREATE TABLE IF NOT EXISTS artists (
    id   INTEGER PRIMARY KEY AUTOINCREMENT,
    name TEXT NOT NULL UNIQUE
);

CREATE TABLE IF NOT EXISTS genres (
    id   INTEGER PRIMARY KEY AUTOINCREMENT,
    name TEXT NOT NULL UNIQUE
);

CREATE TABLE IF NOT EXISTS music_files (
    id                INTEGER PRIMARY KEY AUTOINCREMENT,
    folder_id         INTEGER NOT NULL REFERENCES folders(id) ON DELETE CASCADE,
    path              TEXT NOT NULL UNIQUE,
    file_name         TEXT NOT NULL,
    format_id         TEXT NOT NULL,
    file_size         INTEGER NOT NULL,
    modified_ms       INTEGER NOT NULL,
    title             TEXT,
    artist            TEXT,
    album             TEXT,
    album_artist      TEXT,
    genre             TEXT,
    year              INTEGER,
    track_number      INTEGER,
    track_total       INTEGER,
    disc_number       INTEGER,
    disc_total        INTEGER,
    duration_ms       INTEGER,
    bitrate_kbps      INTEGER,
    sample_rate_hz    INTEGER,
    bit_depth         INTEGER,
    channels          INTEGER,
    artwork_count     INTEGER NOT NULL DEFAULT 0,
    artwork_mime      TEXT,
    artwork_cache_path TEXT,
    album_id          INTEGER REFERENCES albums(id) ON DELETE SET NULL,
    genre_id          INTEGER REFERENCES genres(id) ON DELETE SET NULL,
    added_at          INTEGER NOT NULL,
    updated_at        INTEGER NOT NULL,
    last_seen_at      INTEGER NOT NULL
);

CREATE TABLE IF NOT EXISTS file_artists (
    file_id   INTEGER NOT NULL REFERENCES music_files(id) ON DELETE CASCADE,
    artist_id INTEGER NOT NULL REFERENCES artists(id) ON DELETE CASCADE,
    role      TEXT NOT NULL DEFAULT 'artist',
    position  INTEGER NOT NULL DEFAULT 0,
    PRIMARY KEY (file_id, artist_id, role)
);

CREATE TABLE IF NOT EXISTS file_genres (
    file_id  INTEGER NOT NULL REFERENCES music_files(id) ON DELETE CASCADE,
    genre_id INTEGER NOT NULL REFERENCES genres(id) ON DELETE CASCADE,
    PRIMARY KEY (file_id, genre_id)
);

CREATE TABLE IF NOT EXISTS favorites (
    file_id    INTEGER PRIMARY KEY REFERENCES music_files(id) ON DELETE CASCADE,
    created_at INTEGER NOT NULL
);

CREATE TABLE IF NOT EXISTS scan_history (
    id          INTEGER PRIMARY KEY AUTOINCREMENT,
    folder_id   INTEGER REFERENCES folders(id) ON DELETE SET NULL,
    root_path   TEXT NOT NULL,
    started_at  INTEGER NOT NULL,
    finished_at INTEGER NOT NULL,
    added       INTEGER NOT NULL DEFAULT 0,
    updated     INTEGER NOT NULL DEFAULT 0,
    removed     INTEGER NOT NULL DEFAULT 0,
    skipped     INTEGER NOT NULL DEFAULT 0,
    failed      INTEGER NOT NULL DEFAULT 0,
    status      TEXT NOT NULL
);

CREATE TABLE IF NOT EXISTS edit_history (
    id            INTEGER PRIMARY KEY AUTOINCREMENT,
    file_path     TEXT NOT NULL,
    transaction_id TEXT NOT NULL,
    fields_json   TEXT NOT NULL DEFAULT '[]',
    backup_path   TEXT,
    created_at    INTEGER NOT NULL
);

CREATE TABLE IF NOT EXISTS batch_jobs (
    id          INTEGER PRIMARY KEY AUTOINCREMENT,
    kind        TEXT NOT NULL,
    payload     TEXT NOT NULL DEFAULT '{}',
    status      TEXT NOT NULL DEFAULT 'pending',
    created_at  INTEGER NOT NULL,
    updated_at  INTEGER NOT NULL
);

CREATE TABLE IF NOT EXISTS online_cache (
    cache_key  TEXT PRIMARY KEY,
    payload    TEXT NOT NULL,
    fetched_at INTEGER NOT NULL,
    expires_at INTEGER
);

CREATE TABLE IF NOT EXISTS app_settings (
    key   TEXT PRIMARY KEY,
    value TEXT NOT NULL
);

CREATE INDEX IF NOT EXISTS idx_music_files_folder ON music_files(folder_id);
CREATE INDEX IF NOT EXISTS idx_music_files_album ON music_files(album_id);
CREATE INDEX IF NOT EXISTS idx_music_files_genre ON music_files(genre_id);
CREATE INDEX IF NOT EXISTS idx_music_files_title ON music_files(title);
CREATE INDEX IF NOT EXISTS idx_music_files_artist ON music_files(artist);
CREATE INDEX IF NOT EXISTS idx_music_files_updated ON music_files(updated_at DESC);
CREATE INDEX IF NOT EXISTS idx_file_artists_artist ON file_artists(artist_id);
CREATE INDEX IF NOT EXISTS idx_file_genres_genre ON file_genres(genre_id);
"#;

pub fn now_seconds() -> i64 {
    SystemTime::now()
        .duration_since(UNIX_EPOCH)
        .map(|duration| duration.as_secs() as i64)
        .unwrap_or_default()
}

pub fn upsert_folder(connection: &Connection, path: &str) -> CoreResult<i64> {
    connection.execute(
        "INSERT INTO folders (path, created_at) VALUES (?1, ?2)
         ON CONFLICT(path) DO NOTHING",
        params![path, now_seconds()],
    )?;
    let id = connection.query_row(
        "SELECT id FROM folders WHERE path = ?1",
        params![path],
        |row| row.get(0),
    )?;
    Ok(id)
}

pub fn find_or_create_album(
    connection: &Connection,
    title: Option<&str>,
    album_artist: Option<&str>,
) -> CoreResult<Option<i64>> {
    let Some(title) = title.map(str::trim).filter(|value| !value.is_empty()) else {
        return Ok(None);
    };
    let album_artist = album_artist
        .map(str::trim)
        .filter(|value| !value.is_empty())
        .unwrap_or("Unknown Artist");

    connection.execute(
        "INSERT INTO albums (title, album_artist, created_at) VALUES (?1, ?2, ?3)
         ON CONFLICT(title, album_artist) DO NOTHING",
        params![title, album_artist, now_seconds()],
    )?;
    let id = connection.query_row(
        "SELECT id FROM albums WHERE title = ?1 AND album_artist = ?2",
        params![title, album_artist],
        |row| row.get(0),
    )?;
    Ok(Some(id))
}

pub fn find_or_create_artist(connection: &Connection, name: &str) -> CoreResult<i64> {
    connection.execute(
        "INSERT INTO artists (name) VALUES (?1) ON CONFLICT(name) DO NOTHING",
        params![name],
    )?;
    let id = connection.query_row(
        "SELECT id FROM artists WHERE name = ?1",
        params![name],
        |row| row.get(0),
    )?;
    Ok(id)
}

pub fn find_or_create_genre(connection: &Connection, name: &str) -> CoreResult<i64> {
    connection.execute(
        "INSERT INTO genres (name) VALUES (?1) ON CONFLICT(name) DO NOTHING",
        params![name],
    )?;
    let id = connection.query_row(
        "SELECT id FROM genres WHERE name = ?1",
        params![name],
        |row| row.get(0),
    )?;
    Ok(id)
}

pub fn folder_for_file(connection: &Connection, path: &Path) -> CoreResult<i64> {
    let parent = path
        .parent()
        .map(|value| value.to_string_lossy().to_string())
        .unwrap_or_default();
    upsert_folder(connection, &parent)
}

pub fn existing_file_state(connection: &Connection, path: &str) -> CoreResult<Option<(i64, i64)>> {
    Ok(connection
        .query_row(
            "SELECT file_size, modified_ms FROM music_files WHERE path = ?1",
            params![path],
            |row| Ok((row.get(0)?, row.get(1)?)),
        )
        .optional()?)
}

pub fn delete_file(connection: &Connection, id: i64) -> CoreResult<()> {
    connection.execute("DELETE FROM music_files WHERE id = ?1", params![id])?;
    Ok(())
}

pub fn prune_missing_files(connection: &Connection, folder_id: i64) -> CoreResult<u32> {
    let mut statement =
        connection.prepare("SELECT id, path FROM music_files WHERE folder_id = ?1")?;
    let rows = statement
        .query_map(params![folder_id], |row| {
            Ok((row.get::<_, i64>(0)?, row.get::<_, String>(1)?))
        })?
        .collect::<Result<Vec<_>, _>>()?;

    let mut removed = 0u32;
    for (id, path) in rows {
        if !Path::new(&path).is_file() {
            delete_file(connection, id)?;
            removed += 1;
        }
    }
    Ok(removed)
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn migrates_a_version_one_database_to_the_current_schema() {
        let dir = tempfile::tempdir().unwrap();
        let path = dir.path().join("library.sqlite3");
        let connection = Connection::open(&path).unwrap();
        connection.execute_batch(SCHEMA_V1).unwrap();
        connection.pragma_update(None, "user_version", 1).unwrap();

        migrate(&connection).unwrap();

        let version: i64 = connection
            .query_row("PRAGMA user_version", [], |row| row.get(0))
            .unwrap();
        assert_eq!(version, SCHEMA_VERSION);
        let table: String = connection
            .query_row(
                "SELECT name FROM sqlite_master WHERE type = 'table' AND name = 'rename_history'",
                [],
                |row| row.get(0),
            )
            .unwrap();
        assert_eq!(table, "rename_history");
    }

    #[test]
    fn rejects_a_database_from_a_newer_app_version() {
        let dir = tempfile::tempdir().unwrap();
        let path = dir.path().join("library.sqlite3");
        let connection = Connection::open(&path).unwrap();
        connection
            .pragma_update(None, "user_version", SCHEMA_VERSION + 1)
            .unwrap();

        let error = migrate(&connection).unwrap_err();
        assert!(error.to_string().contains("newer than this app supports"));
    }
}
