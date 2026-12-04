//! Safe file replacement primitives.
//!
//! Design goals:
//! - Never write into the destination file directly.
//! - Verify the candidate bytes before touching the original.
//! - Detect concurrent external edits before replacement.
//! - Keep a verified rollback copy until the new file has been re-read.
//!
//! The journal / batch recovery layer (Phase 4) builds on these primitives.

use std::fs::{self, File};
use std::io::{BufReader, Read, Write};
use std::path::{Path, PathBuf};
use std::thread::sleep;
use std::time::{Duration, SystemTime, UNIX_EPOCH};

use sha2::{Digest, Sha256};
use tempfile::Builder;
use uuid::Uuid;

use crate::error::{CoreError, CoreResult};

const HASH_BUFFER: usize = 64 * 1024;
const REPLACE_ATTEMPTS: usize = 4;

#[derive(Debug, Clone)]
pub struct FileSnapshot {
    pub path: String,
    pub size: u64,
    pub modified_unix_ms: Option<u64>,
    pub sha256: String,
}

#[derive(Debug, Clone)]
pub struct TransactionReport {
    pub transaction_id: String,
    pub target_path: String,
    pub bytes_written: u64,
    pub sha256: String,
    pub backup_path: Option<String>,
    pub verified: bool,
}

/// Hash a file without loading it into memory.
pub fn hash_file(path: &Path) -> CoreResult<String> {
    let file = File::open(path)?;
    let mut reader = BufReader::new(file);
    let mut hasher = Sha256::new();
    let mut buffer = [0u8; HASH_BUFFER];

    loop {
        let read = reader.read(&mut buffer)?;
        if read == 0 {
            break;
        }
        hasher.update(&buffer[..read]);
    }

    Ok(format!("{:x}", hasher.finalize()))
}

pub fn file_snapshot(path: &Path) -> CoreResult<FileSnapshot> {
    let metadata = fs::metadata(path).map_err(|error| {
        if error.kind() == std::io::ErrorKind::NotFound {
            CoreError::FileNotFound(path.to_path_buf())
        } else {
            CoreError::Io(error)
        }
    })?;

    if !metadata.is_file() {
        return Err(CoreError::NotAFile(path.to_path_buf()));
    }

    let modified_unix_ms = metadata
        .modified()
        .ok()
        .and_then(|time| time.duration_since(UNIX_EPOCH).ok())
        .map(|duration| duration.as_millis() as u64);

    Ok(FileSnapshot {
        path: path.to_string_lossy().to_string(),
        size: metadata.len(),
        modified_unix_ms,
        sha256: hash_file(path)?,
    })
}

/// Atomically replace `target` with `bytes`, optionally keeping a verified
/// backup under `backup_dir`.
pub fn safe_replace_bytes(
    target: &Path,
    bytes: &[u8],
    backup_dir: Option<&Path>,
) -> CoreResult<TransactionReport> {
    let expected = file_snapshot(target)?;
    replace_bytes_checked(target, bytes, backup_dir, &expected)
}

/// Variant used when the caller captured the expected snapshot earlier.
pub fn replace_bytes_checked(
    target: &Path,
    bytes: &[u8],
    backup_dir: Option<&Path>,
    expected: &FileSnapshot,
) -> CoreResult<TransactionReport> {
    let symlink_metadata = fs::symlink_metadata(target)?;
    if symlink_metadata.file_type().is_symlink() {
        return Err(CoreError::InvalidArgument(format!(
            "refusing to replace symbolic link {}",
            target.display()
        )));
    }

    let parent = target.parent().ok_or_else(|| {
        CoreError::InvalidArgument(format!(
            "target has no parent directory: {}",
            target.display()
        ))
    })?;

    let transaction_id = Uuid::new_v4().to_string();
    let expected_bytes_hash = sha256_bytes(bytes);

    // 1. Local rollback copy, always in the target directory (same volume).
    let local_backup = keep_temp_copy(target, parent, "musictag-rollback")?;

    let result = (|| -> CoreResult<TransactionReport> {
        // 2. Optional user-visible backup.
        let backup_path = match backup_dir {
            Some(directory) => Some(write_persistent_backup(
                directory,
                target,
                &local_backup,
                &expected.sha256,
                &transaction_id,
            )?),
            None => None,
        };

        // 3. Write and verify the candidate file.
        let candidate = write_verified_candidate(parent, bytes, &expected_bytes_hash)?;

        // 4. Detect external modification before replacing.
        let current = file_snapshot(target)?;
        if current.sha256 != expected.sha256 || current.size != expected.size {
            remove_if_exists(&candidate);
            return Err(CoreError::Conflict(format!(
                "{} changed on disk during the transaction",
                target.display()
            )));
        }

        // 5. Replace, retrying transient Windows sharing violations.
        replace_with_retry(&candidate, target)?;

        // 6. Re-read the destination and verify the exact bytes.
        let written_hash = hash_file(target)?;
        if written_hash != expected_bytes_hash {
            let restore = restore_backup(&local_backup, target, &expected.sha256);
            return Err(CoreError::Verification(match restore {
                Ok(()) => format!(
                    "post-write hash mismatch; original restored from rollback copy (target={})",
                    target.display()
                ),
                Err(restore_error) => {
                    format!("post-write hash mismatch and rollback failed: {restore_error}")
                }
            }));
        }

        Ok(TransactionReport {
            transaction_id,
            target_path: target.to_string_lossy().to_string(),
            bytes_written: bytes.len() as u64,
            sha256: expected_bytes_hash,
            backup_path: backup_path.map(|path| path.to_string_lossy().to_string()),
            verified: true,
        })
    })();

    remove_if_exists(&local_backup);
    result
}

fn sha256_bytes(bytes: &[u8]) -> String {
    let mut hasher = Sha256::new();
    hasher.update(bytes);
    format!("{:x}", hasher.finalize())
}

fn keep_temp_copy(target: &Path, parent: &Path, prefix: &str) -> CoreResult<PathBuf> {
    let mut source = File::open(target)?;
    let mut temp = Builder::new().prefix(prefix).tempfile_in(parent)?;
    std::io::copy(&mut source, &mut temp)?;
    temp.as_file_mut().sync_all()?;
    let (_file, path) = temp.keep().map_err(|error| CoreError::Io(error.error))?;
    let copied_hash = hash_file(&path)?;
    let original_hash = hash_file(target)?;
    if copied_hash != original_hash {
        remove_if_exists(&path);
        return Err(CoreError::Verification(
            "rollback copy does not match the original file".to_string(),
        ));
    }
    Ok(path)
}

fn write_persistent_backup(
    directory: &Path,
    target: &Path,
    local_backup: &Path,
    expected_hash: &str,
    transaction_id: &str,
) -> CoreResult<PathBuf> {
    fs::create_dir_all(directory)?;
    let file_stem = target
        .file_stem()
        .map(|stem| stem.to_string_lossy().to_string())
        .unwrap_or_else(|| "audio".to_string());
    let timestamp = SystemTime::now()
        .duration_since(UNIX_EPOCH)
        .map(|duration| duration.as_millis())
        .unwrap_or(0);
    let short_id = &transaction_id[..8.min(transaction_id.len())];
    let backup_path = directory.join(format!("{file_stem}.{timestamp}.{short_id}.bak"));

    let mut source = File::open(local_backup)?;
    let mut temp = Builder::new()
        .prefix(".musictag-backup")
        .tempfile_in(directory)?;
    std::io::copy(&mut source, &mut temp)?;
    temp.as_file_mut().sync_all()?;
    temp.persist(&backup_path)
        .map_err(|error| CoreError::Io(error.error))?;

    if hash_file(&backup_path)? != expected_hash {
        remove_if_exists(&backup_path);
        return Err(CoreError::Verification(
            "persistent backup failed hash verification".to_string(),
        ));
    }

    Ok(backup_path)
}

fn write_verified_candidate(
    parent: &Path,
    bytes: &[u8],
    expected_hash: &str,
) -> CoreResult<PathBuf> {
    let mut temp = Builder::new()
        .prefix(".musictag-write")
        .tempfile_in(parent)?;
    temp.write_all(bytes)?;
    temp.flush()?;
    temp.as_file_mut().sync_all()?;
    let (_file, path) = temp.keep().map_err(|error| CoreError::Io(error.error))?;

    if hash_file(&path)? != expected_hash {
        remove_if_exists(&path);
        return Err(CoreError::Verification(
            "candidate file failed hash verification before replacement".to_string(),
        ));
    }

    Ok(path)
}

fn replace_with_retry(source: &Path, target: &Path) -> CoreResult<()> {
    let mut last_error = None;
    for attempt in 0..REPLACE_ATTEMPTS {
        match fs::rename(source, target) {
            Ok(()) => return Ok(()),
            Err(error) => {
                let transient = matches!(
                    error.kind(),
                    std::io::ErrorKind::PermissionDenied | std::io::ErrorKind::Interrupted
                );
                last_error = Some(error);
                if !transient || attempt + 1 == REPLACE_ATTEMPTS {
                    break;
                }
                sleep(Duration::from_millis(40 * (attempt as u64 + 1)));
            }
        }
    }

    remove_if_exists(source);
    Err(CoreError::Io(last_error.unwrap_or_else(|| {
        std::io::Error::other("replacement failed without an error")
    })))
}

fn restore_backup(backup: &Path, target: &Path, expected_hash: &str) -> CoreResult<()> {
    let parent = target
        .parent()
        .ok_or_else(|| CoreError::InvalidArgument("target has no parent directory".to_string()))?;
    let mut source = File::open(backup)?;
    let mut temp = Builder::new()
        .prefix(".musictag-restore")
        .tempfile_in(parent)?;
    std::io::copy(&mut source, &mut temp)?;
    temp.as_file_mut().sync_all()?;
    let (_file, path) = temp.keep().map_err(|error| CoreError::Io(error.error))?;

    if hash_file(&path)? != expected_hash {
        remove_if_exists(&path);
        return Err(CoreError::Verification(
            "rollback copy is no longer valid".to_string(),
        ));
    }

    replace_with_retry(&path, target)?;
    if hash_file(target)? != expected_hash {
        return Err(CoreError::Verification(
            "restored file failed hash verification".to_string(),
        ));
    }
    Ok(())
}

fn remove_if_exists(path: &Path) {
    let _ = fs::remove_file(path);
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn snapshot_changes_when_content_changes() {
        let dir = tempfile::tempdir().unwrap();
        let file = dir.path().join("song.mp3");
        fs::write(&file, b"original").unwrap();
        let first = file_snapshot(&file).unwrap();
        fs::write(&file, b"modified-with-different-length").unwrap();
        let second = file_snapshot(&file).unwrap();
        assert_ne!(first.sha256, second.sha256);
        assert_ne!(first.size, second.size);
    }

    #[test]
    fn replaces_verified_bytes_and_keeps_backup() {
        let dir = tempfile::tempdir().unwrap();
        let file = dir.path().join("sample.wav");
        let backup_dir = dir.path().join("backups");
        fs::write(&file, b"ORIGINAL-AUDIO").unwrap();

        let report = safe_replace_bytes(&file, b"NEW-AUDIO-BYTES", Some(&backup_dir)).unwrap();

        assert!(report.verified);
        assert_eq!(fs::read(&file).unwrap(), b"NEW-AUDIO-BYTES");
        let backup_path = PathBuf::from(report.backup_path.expect("backup path"));
        assert_eq!(fs::read(backup_path).unwrap(), b"ORIGINAL-AUDIO");
        assert_eq!(hash_file(&file).unwrap(), report.sha256);
    }

    #[test]
    fn refuses_to_write_when_expected_hash_is_stale() {
        let dir = tempfile::tempdir().unwrap();
        let file = dir.path().join("sample.flac");
        fs::write(&file, b"ORIGINAL").unwrap();
        let stale = file_snapshot(&file).unwrap();
        fs::write(&file, b"CHANGED-EXTERNALLY").unwrap();

        let error = replace_bytes_checked(&file, b"NEW", None, &stale).unwrap_err();
        assert_eq!(error.code(), "E_CONFLICT");
        assert_eq!(fs::read(&file).unwrap(), b"CHANGED-EXTERNALLY");
    }

    #[test]
    fn leaves_original_untouched_when_target_is_missing() {
        let dir = tempfile::tempdir().unwrap();
        let file = dir.path().join("missing.mp3");
        let error = safe_replace_bytes(&file, b"data", None).unwrap_err();
        assert_eq!(error.code(), "E_FILE_NOT_FOUND");
    }

    #[test]
    fn storage_self_test_passes() {
        let outcome = crate::api::run_storage_self_test();
        assert!(outcome.passed, "self test failed: {:?}", outcome.steps);
        assert!(outcome.steps.len() >= 4);
    }
}
