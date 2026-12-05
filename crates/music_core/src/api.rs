//! Public FFI surface consumed by the Flutter application.
//!
//! Keep this module thin: validation, DTO mapping and stable error strings live
//! here; the actual work lives in the domain modules.

use std::path::Path;
use std::time::Instant;

use crate::error::CoreResult;
use crate::formats::{supported_extensions, AudioFormat};
use crate::metadata;
use crate::transaction::{self, FileSnapshot};
use crate::CORE_VERSION;

#[derive(Debug, Clone)]
pub struct CoreInfo {
    pub version: String,
    pub engine: String,
    pub platform: String,
    pub architecture: String,
    pub build_profile: String,
    pub supported_formats: Vec<String>,
}

#[derive(Debug, Clone)]
pub struct FormatInfo {
    pub id: String,
    pub label: String,
    pub extensions: Vec<String>,
}

#[derive(Debug, Clone)]
pub struct TagPair {
    pub key: String,
    pub raw_key: String,
    pub value: String,
}

#[derive(Debug, Clone)]
pub struct ArtworkInfo {
    pub index: u32,
    pub picture_type: String,
    pub mime_type: String,
    pub description: String,
    pub byte_length: u64,
}

#[derive(Debug, Clone)]
pub struct AudioProbe {
    pub path: String,
    pub file_name: String,
    pub format_id: String,
    pub format_label: String,
    pub file_size: u64,
    pub duration_ms: Option<u64>,
    pub overall_bitrate_kbps: Option<u32>,
    pub audio_bitrate_kbps: Option<u32>,
    pub sample_rate_hz: Option<u32>,
    pub bit_depth: Option<u8>,
    pub channels: Option<u8>,
    pub tag_types: Vec<String>,
    pub primary_tag_type: Option<String>,
    pub title: Option<String>,
    pub artist: Option<String>,
    pub album: Option<String>,
    pub album_artist: Option<String>,
    pub genre: Option<String>,
    pub year: Option<u32>,
    pub track_number: Option<u32>,
    pub track_total: Option<u32>,
    pub disc_number: Option<u32>,
    pub disc_total: Option<u32>,
    pub composer: Option<String>,
    pub conductor: Option<String>,
    pub publisher: Option<String>,
    pub copyright: Option<String>,
    pub comment: Option<String>,
    pub lyrics: Option<String>,
    pub bpm: Option<u32>,
    pub isrc: Option<String>,
    pub compilation: Option<bool>,
    pub rating: Option<u8>,
    pub encoder: Option<String>,
    pub grouping: Option<String>,
    pub artwork: Vec<ArtworkInfo>,
    pub extra_tags: Vec<TagPair>,
    pub warnings: Vec<String>,
}

#[derive(Debug, Clone)]
pub struct FileSnapshotInfo {
    pub path: String,
    pub size: u64,
    pub modified_unix_ms: Option<u64>,
    pub sha256: String,
}

#[derive(Debug, Clone)]
pub struct SelfTestStep {
    pub name: String,
    pub passed: bool,
    pub detail: String,
}

#[derive(Debug, Clone)]
pub struct StorageSelfTest {
    pub passed: bool,
    pub duration_ms: u64,
    pub steps: Vec<SelfTestStep>,
}

#[derive(Debug, Clone)]
pub struct TagFieldValue {
    /// Canonical snake_case field name, e.g. `album_artist`, `track_total`.
    pub field: String,
    /// Empty means "remove this field". Most fields accept exactly one value.
    pub values: Vec<String>,
}

#[derive(Debug, Clone)]
pub struct ArtworkEdit {
    /// `add`, `replace`, `remove`, `clear` or `set_front`.
    pub op: String,
    /// Index for `replace` / `remove`; ignored by `add` / `clear`.
    pub index: u32,
    /// Picture type name, e.g. `CoverFront`.
    pub picture_type: String,
    /// `image/png` or `image/jpeg`; an empty value is sniffed from the bytes.
    pub mime_type: String,
    pub description: String,
    pub data: Vec<u8>,
}

#[derive(Debug, Clone)]
pub struct TagEditRequest {
    pub path: String,
    /// SHA-256 captured when the editor opened. Empty means "capture now".
    pub expected_sha256: Option<String>,
    pub updates: Vec<TagFieldValue>,
    pub artwork: Vec<ArtworkEdit>,
    pub create_backup: bool,
    pub backup_dir: Option<String>,
}

#[derive(Debug, Clone)]
pub struct TagDiff {
    pub field: String,
    pub before: String,
    pub after: String,
}

#[derive(Debug, Clone)]
pub struct TagEditResult {
    pub path: String,
    pub transaction_id: String,
    pub bytes_written: u64,
    pub sha256: String,
    pub backup_path: Option<String>,
    pub verified: bool,
    pub diffs: Vec<TagDiff>,
    pub artwork_changed: bool,
    pub warnings: Vec<String>,
}

#[derive(Debug, Clone)]
pub struct BatchEditRequest {
    pub paths: Vec<String>,
    pub updates: Vec<TagFieldValue>,
    pub artwork: Vec<ArtworkEdit>,
    pub create_backup: bool,
    pub backup_dir: Option<String>,
    /// When true nothing is written; the report only contains preview diffs.
    pub dry_run: bool,
}

#[derive(Debug, Clone)]
pub struct BatchEditItem {
    pub path: String,
    pub success: bool,
    pub error: Option<String>,
    pub diffs: Vec<TagDiff>,
    pub transaction_id: Option<String>,
    pub sha256: Option<String>,
    pub backup_path: Option<String>,
}

#[derive(Debug, Clone)]
pub struct BatchEditReport {
    pub dry_run: bool,
    pub requested: u32,
    pub succeeded: u32,
    pub failed: u32,
    pub items: Vec<BatchEditItem>,
}

#[derive(Debug, Clone)]
pub struct EditHistoryEntry {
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
pub struct HistoryUndoOutcome {
    pub path: String,
    pub sha256: String,
    pub bytes_written: u64,
}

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

/// Static engine information. Synchronous because it only reads compile-time data.
#[flutter_rust_bridge::frb(sync)]
pub fn core_info() -> CoreInfo {
    CoreInfo {
        version: CORE_VERSION.to_string(),
        engine: "music_core (Rust + Lofty)".to_string(),
        platform: std::env::consts::OS.to_string(),
        architecture: std::env::consts::ARCH.to_string(),
        build_profile: if cfg!(debug_assertions) {
            "debug".to_string()
        } else {
            "release".to_string()
        },
        supported_formats: AudioFormat::ALL
            .into_iter()
            .map(|format| format.label().to_string())
            .collect(),
    }
}

#[flutter_rust_bridge::frb(sync)]
pub fn format_catalog() -> Vec<FormatInfo> {
    AudioFormat::ALL
        .into_iter()
        .map(|format| FormatInfo {
            id: format.id().to_string(),
            label: format.label().to_string(),
            extensions: format
                .extensions()
                .iter()
                .map(|extension| extension.to_string())
                .collect(),
        })
        .collect()
}

#[flutter_rust_bridge::frb(sync)]
pub fn accepted_extensions() -> Vec<String> {
    supported_extensions()
        .into_iter()
        .map(str::to_string)
        .collect()
}

/// Read real metadata from a local audio file.
///
/// The file is opened read-only; this function never modifies it.
pub fn probe_audio_file(path: String) -> Result<AudioProbe, String> {
    metadata::read_probe(Path::new(&path)).map_err(|error| error.to_api_string())
}

/// Read a file snapshot (size, mtime, SHA-256) without modifying the file.
pub fn inspect_file(path: String) -> Result<FileSnapshotInfo, String> {
    transaction::file_snapshot(Path::new(&path))
        .map(snapshot_to_dto)
        .map_err(|error| error.to_api_string())
}

/// Apply tag and artwork changes through the verified write pipeline.
///
/// Only fields present in `updates` are touched. Unlisted fields, unknown
/// frames and other tag types are left to Lofty's normal preservation rules.
pub fn save_tag_edit(request: TagEditRequest) -> Result<TagEditResult, String> {
    metadata::write::edit_tags(&request).map_err(|error| error.to_api_string())
}

/// Read one embedded picture by index.
pub fn read_artwork(path: String, index: u32) -> Result<Vec<u8>, String> {
    metadata::write::read_artwork(Path::new(&path), index).map_err(|error| error.to_api_string())
}

/// Exercise the safe-write pipeline against disposable temporary files.
///
/// This never touches user music. It is exposed in Settings > Diagnostics so a
/// user (or CI) can confirm the platform still supports verified replacement.
#[flutter_rust_bridge::frb(sync)]
pub fn run_storage_self_test() -> StorageSelfTest {
    let started = Instant::now();
    let mut steps: Vec<SelfTestStep> = Vec::new();

    let run = || -> CoreResult<Vec<SelfTestStep>> {
        let directory = tempfile::Builder::new()
            .prefix("musictag-selftest")
            .tempdir()?;
        let target = directory.path().join("self-test.wav");
        let backup_dir = directory.path().join("backups");
        let original = b"RIFF\x00\x00\x00\x00WAVEfmt selftest";
        let replacement = b"RIFF\x00\x00\x00\x00WAVEfmt selftest-updated";

        std::fs::write(&target, original)?;
        let mut local_steps = Vec::new();

        local_steps.push(SelfTestStep {
            name: "temporary workspace".to_string(),
            passed: true,
            detail: format!("created at {}", directory.path().display()),
        });

        let before = transaction::file_snapshot(&target)?;
        local_steps.push(SelfTestStep {
            name: "snapshot original".to_string(),
            passed: true,
            detail: format!("{} bytes, sha256 {}", before.size, &before.sha256[..12]),
        });

        let report = transaction::safe_replace_bytes(&target, replacement, Some(&backup_dir))?;
        local_steps.push(SelfTestStep {
            name: "verified replacement".to_string(),
            passed: report.verified,
            detail: format!(
                "transaction {}, backup {}",
                &report.transaction_id[..8],
                report.backup_path.is_some()
            ),
        });

        let restored_bytes = std::fs::read(&target)?;
        local_steps.push(SelfTestStep {
            name: "read back written data".to_string(),
            passed: restored_bytes == replacement,
            detail: format!("{} bytes match the candidate", restored_bytes.len()),
        });

        let backup_path = report
            .backup_path
            .ok_or_else(|| crate::error::CoreError::Verification("backup missing".into()))?;
        let backup_bytes = std::fs::read(backup_path)?;
        local_steps.push(SelfTestStep {
            name: "verify rollback backup".to_string(),
            passed: backup_bytes == original,
            detail: "backup contains the original bytes".to_string(),
        });

        let stale = before;
        match transaction::replace_bytes_checked(&target, b"conflict", None, &stale) {
            Err(error) if error.code() == "E_CONFLICT" => local_steps.push(SelfTestStep {
                name: "reject stale write".to_string(),
                passed: true,
                detail: "external modification detected".to_string(),
            }),
            Err(error) => return Err(error),
            Ok(_) => {
                return Err(crate::error::CoreError::Verification(
                    "stale write was not rejected".to_string(),
                ))
            }
        }

        Ok(local_steps)
    };

    match run() {
        Ok(mut completed) => {
            steps.append(&mut completed);
            StorageSelfTest {
                passed: steps.iter().all(|step| step.passed),
                duration_ms: started.elapsed().as_millis() as u64,
                steps,
            }
        }
        Err(error) => {
            steps.push(SelfTestStep {
                name: "storage pipeline".to_string(),
                passed: false,
                detail: error.to_api_string(),
            });
            StorageSelfTest {
                passed: false,
                duration_ms: started.elapsed().as_millis() as u64,
                steps,
            }
        }
    }
}

/// Scan a folder into the on-disk library index.
///
/// The scan is incremental: unchanged files are only touched with a fresh
/// `last_seen_at`. Missing files under this root are removed from the index.
pub async fn library_scan(
    db_path: String,
    root_path: String,
    artwork_dir: String,
    force: bool,
) -> Result<LibraryScanReport, String> {
    crate::library::scan_folder(
        Path::new(&db_path),
        Path::new(&root_path),
        Path::new(&artwork_dir),
        force,
    )
    .map(scan_report_to_dto)
    .map_err(|error| error.to_api_string())
}

/// Import an explicit set of audio files into the library index.
pub async fn library_import_files(
    db_path: String,
    paths: Vec<String>,
    artwork_dir: String,
) -> Result<LibraryScanReport, String> {
    let paths: Vec<std::path::PathBuf> = paths.into_iter().map(std::path::PathBuf::from).collect();
    crate::library::import_files(Path::new(&db_path), &paths, Path::new(&artwork_dir))
        .map(scan_report_to_dto)
        .map_err(|error| error.to_api_string())
}

#[flutter_rust_bridge::frb(sync)]
pub fn library_stats(db_path: String) -> Result<LibraryStats, String> {
    crate::library::stats(Path::new(&db_path))
        .map(|value| LibraryStats {
            track_count: value.track_count,
            album_count: value.album_count,
            artist_count: value.artist_count,
            genre_count: value.genre_count,
            total_bytes: value.total_bytes,
            favorite_count: value.favorite_count,
            last_scan_at: value.last_scan_at,
        })
        .map_err(|error| error.to_api_string())
}

#[flutter_rust_bridge::frb(sync)]
pub fn library_songs(
    db_path: String,
    search: Option<String>,
    sort: String,
    favorite_only: bool,
    folder_prefix: Option<String>,
    limit: u32,
    offset: u32,
) -> Result<SongPage, String> {
    crate::library::songs(
        Path::new(&db_path),
        search.as_deref(),
        &sort,
        favorite_only,
        folder_prefix.as_deref(),
        limit,
        offset,
    )
    .map(|page| SongPage {
        total: page.total,
        items: page.items.into_iter().map(song_to_dto).collect(),
    })
    .map_err(|error| error.to_api_string())
}

#[flutter_rust_bridge::frb(sync)]
pub fn library_albums(db_path: String) -> Result<Vec<AlbumRow>, String> {
    crate::library::albums(Path::new(&db_path))
        .map(|rows| {
            rows.into_iter()
                .map(|row| AlbumRow {
                    id: row.id,
                    title: row.title,
                    album_artist: row.album_artist,
                    track_count: row.track_count,
                    year: row.year,
                    cover_path: row.cover_path,
                })
                .collect()
        })
        .map_err(|error| error.to_api_string())
}

#[flutter_rust_bridge::frb(sync)]
pub fn library_artists(db_path: String) -> Result<Vec<ArtistRow>, String> {
    crate::library::artists(Path::new(&db_path))
        .map(|rows| {
            rows.into_iter()
                .map(|row| ArtistRow {
                    id: row.id,
                    name: row.name,
                    track_count: row.track_count,
                    album_count: row.album_count,
                })
                .collect()
        })
        .map_err(|error| error.to_api_string())
}

#[flutter_rust_bridge::frb(sync)]
pub fn library_genres(db_path: String) -> Result<Vec<GenreRow>, String> {
    crate::library::genres(Path::new(&db_path))
        .map(|rows| {
            rows.into_iter()
                .map(|row| GenreRow {
                    id: row.id,
                    name: row.name,
                    track_count: row.track_count,
                })
                .collect()
        })
        .map_err(|error| error.to_api_string())
}

#[flutter_rust_bridge::frb(sync)]
pub fn library_folders(db_path: String) -> Result<Vec<FolderRow>, String> {
    crate::library::folders(Path::new(&db_path))
        .map(|rows| {
            rows.into_iter()
                .map(|row| FolderRow {
                    id: row.id,
                    path: row.path,
                    file_count: row.file_count,
                    last_scan_at: row.last_scan_at,
                })
                .collect()
        })
        .map_err(|error| error.to_api_string())
}

#[flutter_rust_bridge::frb(sync)]
pub fn library_album_tracks(db_path: String, album_id: i32) -> Result<Vec<SongRow>, String> {
    crate::library::album_tracks(Path::new(&db_path), album_id)
        .map(|rows| rows.into_iter().map(song_to_dto).collect())
        .map_err(|error| error.to_api_string())
}

#[flutter_rust_bridge::frb(sync)]
pub fn library_set_favorite(db_path: String, file_id: i32, favorite: bool) -> Result<bool, String> {
    crate::library::set_favorite(Path::new(&db_path), file_id, favorite)
        .map_err(|error| error.to_api_string())
}

#[flutter_rust_bridge::frb(sync)]
pub fn library_song(db_path: String, file_id: i32) -> Result<Option<SongRow>, String> {
    crate::library::song(Path::new(&db_path), file_id)
        .map(|row| row.map(song_to_dto))
        .map_err(|error| error.to_api_string())
}

#[flutter_rust_bridge::frb(sync)]
pub fn library_remove_folder(db_path: String, folder_id: i32) -> Result<bool, String> {
    crate::library::remove_folder(Path::new(&db_path), folder_id)
        .map_err(|error| error.to_api_string())
}

#[flutter_rust_bridge::frb(sync)]
pub fn online_cache_get(db_path: String, cache_key: String) -> Result<Option<String>, String> {
    crate::library::cache_get(Path::new(&db_path), &cache_key)
        .map_err(|error| error.to_api_string())
}

#[flutter_rust_bridge::frb(sync)]
pub fn online_cache_put(
    db_path: String,
    cache_key: String,
    payload: String,
    ttl_seconds: u64,
) -> Result<(), String> {
    crate::library::cache_put(Path::new(&db_path), &cache_key, &payload, ttl_seconds)
        .map_err(|error| error.to_api_string())
}

#[flutter_rust_bridge::frb(sync)]
pub fn online_cache_clear(db_path: String, prefix: String) -> Result<u64, String> {
    crate::library::cache_clear(Path::new(&db_path), &prefix).map_err(|error| error.to_api_string())
}

pub async fn batch_edit(request: BatchEditRequest) -> Result<BatchEditReport, String> {
    Ok(crate::metadata::batch::batch_edit(&request))
}

#[flutter_rust_bridge::frb(sync)]
pub fn library_record_edit(
    db_path: String,
    file_path: String,
    transaction_id: String,
    after_sha256: String,
    fields_json: String,
    backup_path: Option<String>,
) -> Result<i64, String> {
    crate::library::record_edit(
        Path::new(&db_path),
        &file_path,
        &transaction_id,
        &after_sha256,
        &fields_json,
        backup_path.as_deref(),
    )
    .map_err(|error| error.to_api_string())
}

#[flutter_rust_bridge::frb(sync)]
pub fn library_edit_history(
    db_path: String,
    file_path: Option<String>,
    limit: u32,
) -> Result<Vec<EditHistoryEntry>, String> {
    crate::library::list_history(Path::new(&db_path), file_path.as_deref(), limit)
        .map(|rows| {
            rows.into_iter()
                .map(|row| EditHistoryEntry {
                    id: row.id,
                    file_path: row.file_path,
                    transaction_id: row.transaction_id,
                    fields_json: row.fields_json,
                    backup_path: row.backup_path,
                    after_sha256: row.after_sha256,
                    status: row.status,
                    created_at: row.created_at,
                })
                .collect()
        })
        .map_err(|error| error.to_api_string())
}

#[flutter_rust_bridge::frb(sync)]
pub fn library_undo_edit(db_path: String, history_id: i64) -> Result<HistoryUndoOutcome, String> {
    crate::library::undo_edit(Path::new(&db_path), history_id)
        .map(|result| HistoryUndoOutcome {
            path: result.path,
            sha256: result.sha256,
            bytes_written: result.bytes_written,
        })
        .map_err(|error| error.to_api_string())
}

fn scan_report_to_dto(report: crate::library::LibraryScanReport) -> LibraryScanReport {
    LibraryScanReport {
        root_path: report.root_path,
        scanned: report.scanned,
        added: report.added,
        updated: report.updated,
        removed: report.removed,
        skipped: report.skipped,
        failed: report.failed,
        duration_ms: report.duration_ms,
        errors: report.errors,
    }
}

fn song_to_dto(row: crate::library::SongRow) -> SongRow {
    SongRow {
        id: row.id,
        path: row.path,
        file_name: row.file_name,
        format_id: row.format_id,
        title: row.title,
        artist: row.artist,
        album: row.album,
        album_artist: row.album_artist,
        genre: row.genre,
        year: row.year,
        track_number: row.track_number,
        duration_ms: row.duration_ms,
        bitrate_kbps: row.bitrate_kbps,
        sample_rate_hz: row.sample_rate_hz,
        artwork_path: row.artwork_path,
        is_favorite: row.is_favorite,
        added_at: row.added_at,
        updated_at: row.updated_at,
    }
}

fn snapshot_to_dto(snapshot: FileSnapshot) -> FileSnapshotInfo {
    FileSnapshotInfo {
        path: snapshot.path,
        size: snapshot.size,
        modified_unix_ms: snapshot.modified_unix_ms,
        sha256: snapshot.sha256,
    }
}

#[derive(Debug, Clone)]
pub struct RenamePlanItem {
    pub file_id: i32,
    pub source_path: String,
    pub target_path: String,
    pub status: String,
    pub error: Option<String>,
}

#[derive(Debug, Clone)]
pub struct RenamePlan {
    pub template: String,
    pub target_root: String,
    pub items: Vec<RenamePlanItem>,
    pub ready: u32,
    pub unchanged: u32,
    pub conflicts: u32,
    pub errors: u32,
}

#[derive(Debug, Clone)]
pub struct RenameResultItem {
    pub file_id: i32,
    pub source_path: String,
    pub target_path: String,
    pub success: bool,
    pub error: Option<String>,
    pub history_id: Option<i64>,
}

#[derive(Debug, Clone)]
pub struct RenameReport {
    pub dry_run: bool,
    pub requested: u32,
    pub renamed: u32,
    pub unchanged: u32,
    pub failed: u32,
    pub items: Vec<RenameResultItem>,
}

#[derive(Debug, Clone)]
pub struct RenameHistoryEntry {
    pub id: i64,
    pub file_id: Option<i32>,
    pub old_path: String,
    pub new_path: String,
    pub created_at: u64,
    pub status: String,
}

#[derive(Debug, Clone)]
pub struct NormalizeOptions {
    pub trim: bool,
    pub collapse_whitespace: bool,
    pub strip_zero_width: bool,
    pub capitalize_words: bool,
}

#[derive(Debug, Clone)]
pub struct NormalizeRequest {
    pub paths: Vec<String>,
    pub options: NormalizeOptions,
    pub dry_run: bool,
    pub create_backup: bool,
    pub backup_dir: Option<String>,
}

#[derive(Debug, Clone)]
pub struct NormalizeItem {
    pub path: String,
    pub success: bool,
    pub error: Option<String>,
    pub diffs: Vec<TagDiff>,
    pub transaction_id: Option<String>,
    pub sha256: Option<String>,
    pub backup_path: Option<String>,
}

#[derive(Debug, Clone)]
pub struct NormalizeReport {
    pub dry_run: bool,
    pub requested: u32,
    pub changed: u32,
    pub unchanged: u32,
    pub failed: u32,
    pub items: Vec<NormalizeItem>,
}

pub async fn library_plan_renames(
    db_path: String,
    file_ids: Vec<i32>,
    template: String,
    target_root: Option<String>,
) -> Result<RenamePlan, String> {
    crate::library::plan_renames(
        Path::new(&db_path),
        &file_ids,
        &template,
        target_root.as_deref(),
    )
    .map(|plan| RenamePlan {
        template: plan.template,
        target_root: plan.target_root,
        items: plan
            .items
            .into_iter()
            .map(|item| RenamePlanItem {
                file_id: item.file_id,
                source_path: item.source_path,
                target_path: item.target_path,
                status: item.status,
                error: item.error,
            })
            .collect(),
        ready: plan.ready,
        unchanged: plan.unchanged,
        conflicts: plan.conflicts,
        errors: plan.errors,
    })
    .map_err(|error| error.to_api_string())
}

pub async fn library_apply_renames(
    db_path: String,
    file_ids: Vec<i32>,
    template: String,
    target_root: Option<String>,
) -> Result<RenameReport, String> {
    crate::library::apply_renames(
        Path::new(&db_path),
        &file_ids,
        &template,
        target_root.as_deref(),
    )
    .map(|report| RenameReport {
        dry_run: report.dry_run,
        requested: report.requested,
        renamed: report.renamed,
        unchanged: report.unchanged,
        failed: report.failed,
        items: report
            .items
            .into_iter()
            .map(|item| RenameResultItem {
                file_id: item.file_id,
                source_path: item.source_path,
                target_path: item.target_path,
                success: item.success,
                error: item.error,
                history_id: item.history_id,
            })
            .collect(),
    })
    .map_err(|error| error.to_api_string())
}

#[flutter_rust_bridge::frb(sync)]
pub fn library_rename_history(
    db_path: String,
    limit: u32,
) -> Result<Vec<RenameHistoryEntry>, String> {
    crate::library::rename_history(Path::new(&db_path), limit)
        .map(|rows| {
            rows.into_iter()
                .map(|row| RenameHistoryEntry {
                    id: row.id,
                    file_id: row.file_id,
                    old_path: row.old_path,
                    new_path: row.new_path,
                    created_at: row.created_at,
                    status: row.status,
                })
                .collect()
        })
        .map_err(|error| error.to_api_string())
}

pub async fn library_undo_rename(
    db_path: String,
    history_id: i64,
) -> Result<RenameHistoryEntry, String> {
    crate::library::undo_rename(Path::new(&db_path), history_id)
        .map(|row| RenameHistoryEntry {
            id: row.id,
            file_id: row.file_id,
            old_path: row.old_path,
            new_path: row.new_path,
            created_at: row.created_at,
            status: row.status,
        })
        .map_err(|error| error.to_api_string())
}

pub async fn normalize_tags(request: NormalizeRequest) -> NormalizeReport {
    crate::metadata::normalize::normalize_batch(&request)
}
