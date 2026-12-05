//! Conservative text normalization for existing tags.
//!
//! Normalization never invents values: it only trims/collapses whitespace,
//! removes invisible characters and optionally capitalizes words. Multi-value
//! fields (read as `"; "`-joined strings) stay multi-value.

use std::path::Path;

use crate::api::{
    NormalizeItem, NormalizeOptions, NormalizeReport, NormalizeRequest, TagFieldValue,
};

use super::read_probe;
use super::write::{edit_tags, preview_updates};

fn normalize_text(value: &str, options: &NormalizeOptions) -> String {
    let mut cleaned = String::with_capacity(value.len());
    for character in value.chars() {
        if options.strip_zero_width
            && matches!(
                character,
                '\u{200B}' | '\u{200C}' | '\u{200D}' | '\u{2060}' | '\u{FEFF}'
            )
        {
            continue;
        }
        if character.is_control() {
            cleaned.push(' ');
        } else if character == '\u{00A0}' {
            cleaned.push(' ');
        } else {
            cleaned.push(character);
        }
    }

    if options.collapse_whitespace {
        cleaned = cleaned.split_whitespace().collect::<Vec<_>>().join(" ");
    }
    if options.trim {
        cleaned = cleaned.trim().to_string();
    }
    if options.capitalize_words {
        cleaned = cleaned
            .split(' ')
            .map(capitalize_word)
            .collect::<Vec<_>>()
            .join(" ");
    }
    cleaned
}

fn capitalize_word(word: &str) -> String {
    let mut characters = word.chars();
    let Some(first) = characters.next() else {
        return String::new();
    };
    let mut output = String::new();
    output.extend(first.to_uppercase());
    output.push_str(characters.as_str());
    output
}

fn split_values(value: &str) -> Vec<String> {
    value
        .split("; ")
        .map(str::trim)
        .filter(|value| !value.is_empty())
        .map(ToString::to_string)
        .collect()
}

fn normalized_values(value: &str, options: &NormalizeOptions, multi: bool) -> Vec<String> {
    if multi {
        split_values(value)
            .into_iter()
            .map(|value| normalize_text(&value, options))
            .filter(|value| !value.is_empty())
            .collect()
    } else {
        let value = normalize_text(value, options);
        if value.is_empty() {
            Vec::new()
        } else {
            vec![value]
        }
    }
}

fn push_if_changed(
    updates: &mut Vec<TagFieldValue>,
    field: &str,
    before: Option<&str>,
    after: Vec<String>,
) {
    let Some(before) = before.map(str::trim).filter(|value| !value.is_empty()) else {
        return;
    };
    let joined = after.join("; ");
    if before != joined {
        updates.push(TagFieldValue {
            field: field.to_string(),
            values: after,
        });
    }
}

fn updates_for(
    path: &Path,
    options: &NormalizeOptions,
) -> crate::error::CoreResult<Vec<TagFieldValue>> {
    let probe = read_probe(path)?;
    let mut updates = Vec::new();

    push_if_changed(
        &mut updates,
        "title",
        probe.title.as_deref(),
        normalized_values(probe.title.as_deref().unwrap_or_default(), options, false),
    );
    push_if_changed(
        &mut updates,
        "album",
        probe.album.as_deref(),
        normalized_values(probe.album.as_deref().unwrap_or_default(), options, false),
    );
    push_if_changed(
        &mut updates,
        "artist",
        probe.artist.as_deref(),
        normalized_values(probe.artist.as_deref().unwrap_or_default(), options, true),
    );
    push_if_changed(
        &mut updates,
        "album_artist",
        probe.album_artist.as_deref(),
        normalized_values(
            probe.album_artist.as_deref().unwrap_or_default(),
            options,
            true,
        ),
    );
    push_if_changed(
        &mut updates,
        "genre",
        probe.genre.as_deref(),
        normalized_values(probe.genre.as_deref().unwrap_or_default(), options, true),
    );
    push_if_changed(
        &mut updates,
        "composer",
        probe.composer.as_deref(),
        normalized_values(probe.composer.as_deref().unwrap_or_default(), options, true),
    );
    push_if_changed(
        &mut updates,
        "comment",
        probe.comment.as_deref(),
        normalized_values(probe.comment.as_deref().unwrap_or_default(), options, false),
    );

    Ok(updates)
}

pub fn normalize_batch(request: &NormalizeRequest) -> NormalizeReport {
    let mut items = Vec::with_capacity(request.paths.len());
    let mut changed = 0u32;
    let mut unchanged = 0u32;
    let mut failed = 0u32;

    for path in &request.paths {
        let path_ref = Path::new(path);
        let updates = match updates_for(path_ref, &request.options) {
            Ok(updates) => updates,
            Err(error) => {
                failed += 1;
                items.push(NormalizeItem {
                    path: path.clone(),
                    success: false,
                    error: Some(error.to_api_string()),
                    diffs: Vec::new(),
                    transaction_id: None,
                    sha256: None,
                    backup_path: None,
                });
                continue;
            }
        };

        if updates.is_empty() {
            unchanged += 1;
            items.push(NormalizeItem {
                path: path.clone(),
                success: true,
                error: None,
                diffs: Vec::new(),
                transaction_id: None,
                sha256: None,
                backup_path: None,
            });
            continue;
        }

        if request.dry_run {
            match preview_updates(path_ref, &updates) {
                Ok(diffs) => {
                    if diffs.is_empty() {
                        unchanged += 1;
                    } else {
                        changed += 1;
                    }
                    items.push(NormalizeItem {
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
                    items.push(NormalizeItem {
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

        let single = crate::api::TagEditRequest {
            path: path.clone(),
            expected_sha256: None,
            updates,
            artwork: Vec::new(),
            create_backup: request.create_backup,
            backup_dir: request.backup_dir.clone(),
        };
        match edit_tags(&single) {
            Ok(result) => {
                changed += 1;
                items.push(NormalizeItem {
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
                items.push(NormalizeItem {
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

    NormalizeReport {
        dry_run: request.dry_run,
        requested: request.paths.len() as u32,
        changed,
        unchanged,
        failed,
        items,
    }
}

#[cfg(test)]
mod tests {
    use super::*;

    fn options() -> NormalizeOptions {
        NormalizeOptions {
            trim: true,
            collapse_whitespace: true,
            strip_zero_width: true,
            capitalize_words: false,
        }
    }

    #[test]
    fn collapses_spaces_and_removes_invisibles() {
        assert_eq!(
            normalize_text("  Moonlit\u{200B}   Garden  ", &options()),
            "Moonlit Garden"
        );
        assert_eq!(normalize_text("A\u{00A0}\tB", &options()), "A B");
    }

    #[test]
    fn capitalizes_without_lowercasing_the_rest() {
        let mut values = options();
        values.capitalize_words = true;
        assert_eq!(normalize_text("moonlit garden", &values), "Moonlit Garden");
        assert_eq!(normalize_text("AC/DC live", &values), "AC/DC Live");
    }
}
