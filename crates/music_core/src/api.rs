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
    /// `add`, `replace`, `remove` or `clear`.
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

fn snapshot_to_dto(snapshot: FileSnapshot) -> FileSnapshotInfo {
    FileSnapshotInfo {
        path: snapshot.path,
        size: snapshot.size,
        modified_unix_ms: snapshot.modified_unix_ms,
        sha256: snapshot.sha256,
    }
}
