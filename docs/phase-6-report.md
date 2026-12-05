# Phase 6 Report — Rename, Normalization and Batch Covers

Date: 2026-12-05
Version: 0.1.2

## Completed

### Template rename
- Token templates: `%title%`, `%artist%`, `%album%`, `%albumartist%`,
  `%album_artist%`, `%genre%`, `%composer%`, `%comment%`, `%year%`,
  `%track%`, `%track2%`, `%tracktotal%`, `%disc%`, `%disc2%`,
  `%disctotal%`, `%isrc%`, `%bpm%`, `%filename%`, `%ext%`.
- `%%` escapes a literal percent; unknown or unclosed tokens are rejected.
- Path sanitization: Windows-invalid characters, control characters, trailing
  dots/spaces, reserved device names, 120-character segments, 240-character
  total path, `..` and absolute templates rejected.
- Preview classifies each file as `ready`, `unchanged`, `conflict` or `error`.
  Duplicate targets and existing files are never overwritten.
- Apply moves the file (same-volume rename or copy+temp+rename+remove),
  updates `music_files.path`, `file_name` and `folder_id`, and writes
  `rename_history` in one transaction. If the DB write fails, the move is
  rolled back.
- Rename history supports undo with an existence check on the target.

### Normalization
- Options: trim, collapse whitespace, strip zero-width/control characters,
  capitalize words without lowercasing the rest.
- Applies to title, album, artist, album artist, genre, composer and comment.
- Multi-value fields split on `"; "`.
- Dry-run preview and real apply share the same diff renderer.
- Apply writes through the verified tag pipeline and records edit history.

### Batch front cover
- New `set_front` artwork operation removes existing front covers and adds the
  supplied PNG/JPEG, leaving exactly one front cover.
- Batch dialog validates signature and size (12 MB) before writing.
- Operations run per file with backups and a report.

### Flutter UI
- Rename dialog with presets, live preview, apply confirmation and history.
- Normalize dialog with options, preview table and apply.
- Batch page toolbar for Rename / Normalize / Front cover on the current
  selection.
- Fake repository updated; widget tests for rename and normalize previews.

## Files

Rust:
- `crates/music_core/src/library/db.rs` (schema v3, rename history)
- `crates/music_core/src/library/rename.rs` (new)
- `crates/music_core/src/library/mod.rs`
- `crates/music_core/src/metadata/normalize.rs` (new)
- `crates/music_core/src/metadata/mod.rs`
- `crates/music_core/src/metadata/write.rs` (`set_front`)
- `crates/music_core/src/api.rs`
- `crates/music_core/tests/rename_normalize.rs` (new)

Flutter:
- `apps/flutter_app/lib/data/library_repository.dart`
- `apps/flutter_app/lib/features/library/rename_dialog.dart` (new)
- `apps/flutter_app/lib/features/library/normalize_dialog.dart` (new)
- `apps/flutter_app/lib/features/library/cover_actions.dart` (new)
- `apps/flutter_app/lib/features/batch/batch_page.dart`
- `apps/flutter_app/lib/features/settings/settings_page.dart`
- `apps/flutter_app/test/support/test_doubles.dart`
- `apps/flutter_app/test/rename_normalize_test.dart` (new)
- `apps/flutter_app/integration_test/core_engine_test.dart`

Docs/CI:
- `README.md`, `docs/architecture.md`, `docs/phase-6-report.md`
- `.github/workflows/build.yml` (0.1.2 names)
- `apps/flutter_app/pubspec.yaml` (0.1.2+3)
- `scripts/package_windows.ps1` (0.1.2)

## Verification

```text
cargo test -p music_core        40 passed (19 unit + 4 rename_normalize +
                                4 library + 13 tag_write)
flutter analyze                 No issues
flutter test                    27 passed
windows integration tests       10 passed
```

Integration coverage added:
- Rename an MP3 from tags, verify the new path on disk, SQLite update and
  undo back to the original path.
- Normalize a tag with leading/trailing whitespace and a zero-width space,
  verify the dry-run count, apply with a backup and read back the clean value.

## Known limitations

- Rename plans are computed from the current tag snapshot; edits between
  preview and apply can change the target. The apply step re-checks existence
  but does not re-render from fresh tags.
- Cross-volume moves use copy+verify+delete rather than a filesystem atomic
  rename.
- `batch_jobs` remains unused; batch runs are synchronous and capped at 500.
- Normalization only targets the seven supported text fields; custom fields
  and ratings are untouched.
- Android SAF / iOS security-scoped roots are still Phase 7.
- APE remains read-only; M4A covers still lose type/description.

## Next phase

Phase 7: Windows/Android/iOS adaptation — persistent SAF and security-scoped
library roots, permissions, mobile pickers, background/large-file behavior,
and device-level verification.
