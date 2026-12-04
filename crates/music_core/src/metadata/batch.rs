//! Batch tag edits with a non-destructive dry-run preview.

use std::path::Path;

use crate::api::{BatchEditItem, BatchEditReport, BatchEditRequest, TagEditRequest};

use super::write::{edit_tags, preview_updates};

pub fn batch_edit(request: &BatchEditRequest) -> BatchEditReport {
    let mut items = Vec::with_capacity(request.paths.len());
    let mut succeeded = 0u32;
    let mut failed = 0u32;

    for path in &request.paths {
        if request.dry_run {
            match preview_updates(Path::new(path), &request.updates) {
                Ok(diffs) => {
                    succeeded += 1;
                    items.push(BatchEditItem {
                        path: path.clone(),
                        success: true,
                        error: None,
                        diffs,
                        transaction_id: None,
                        sha256: None,
                        backup_path: None,
                    });
                }
                Err(error) => {
                    failed += 1;
                    items.push(BatchEditItem {
                        path: path.clone(),
                        success: false,
                        error: Some(error.to_api_string()),
                        diffs: Vec::new(),
                        transaction_id: None,
                        sha256: None,
                        backup_path: None,
                    });
                }
            }
            continue;
        }

        let single = TagEditRequest {
            path: path.clone(),
            expected_sha256: None,
            updates: request.updates.clone(),
            artwork: request.artwork.clone(),
            create_backup: request.create_backup,
            backup_dir: request.backup_dir.clone(),
        };
        match edit_tags(&single) {
            Ok(result) => {
                succeeded += 1;
                items.push(BatchEditItem {
                    path: path.clone(),
                    success: true,
                    error: None,
                    diffs: result.diffs,
                    transaction_id: Some(result.transaction_id),
                    sha256: Some(result.sha256),
                    backup_path: result.backup_path,
                });
            }
            Err(error) => {
                failed += 1;
                items.push(BatchEditItem {
                    path: path.clone(),
                    success: false,
                    error: Some(error.to_api_string()),
                    diffs: Vec::new(),
                    transaction_id: None,
                    sha256: None,
                    backup_path: None,
                });
            }
        }
    }

    BatchEditReport {
        dry_run: request.dry_run,
        requested: request.paths.len() as u32,
        succeeded,
        failed,
        items,
    }
}
