# Phase 9 - Folder-first workspace and batch tools

Reference: Music Tag 1.0.9 (WinForms). Goal: keep the modern Material 3
visual language while matching the reference app's tag-editing workflow.

## Completed

- Folder-first desktop workspace at `/workspace` and as the default route:
  menu bar, toolbar, permanent left tag editor, dense sortable table,
  filter/search field, status bar with selected count and duration.
- Folder-prefix query in Rust/SQLite so opening a folder lists only that tree;
  folder display strips the Windows `\\?\` prefix.
- Embedded `TagEditorPage` (compact mode) with save, online metadata, history,
  cover preview and unsaved state.
- Batch tools:
  - Auto-match tags against MusicBrainz with per-track candidate selection,
    preview and explicit apply (opt-in provider, verified backups).
  - Lyrics export to LRC and LRC import into tag fields.
  - Embedded cover extraction to PNG/JPEG files.
  - Filename-to-tags with template parsing.
  - Traditional/Simplified Chinese conversion using an in-repo character map.
  - Clear all writable tags with a verified backup.
- Chinese and English labels for the new dialogs and menus.
- MIT licensing preserved: the GPL `zhconv` crate was rejected; the T/S map is
  in-repo and intentionally limited.
- Tests:
  - Rust: 46 passed.
  - Flutter unit/widget: 46 passed.
  - Windows FFI integration: 12 passed.
  - `flutter analyze`: clean.

## Files

- `apps/flutter_app/lib/features/workspace/workspace_page.dart`
- `apps/flutter_app/lib/features/workspace/auto_match_dialog.dart`
- `apps/flutter_app/lib/features/workspace/local_tools_dialog.dart`
- `apps/flutter_app/lib/data/local_tools.dart`
- `apps/flutter_app/lib/data/chinese_variants.dart`
- `apps/flutter_app/lib/features/tag_editor/tag_editor_page.dart` (embedded mode)
- `apps/flutter_app/lib/data/library_repository.dart` (folder prefix)
- `crates/music_core/src/library/query.rs`, `src/api.rs`
- `apps/flutter_app/test/local_tools_test.dart`
- `apps/flutter_app/test/auto_match_dialog_test.dart`
- `apps/flutter_app/test/workspace_page_test.dart`
- `apps/flutter_app/integration_test/core_engine_test.dart`

## Commands

```powershell
cargo test -p music_core
cd apps/flutter_app
flutter analyze
flutter test
flutter test integration_test/core_engine_test.dart -d windows
flutter build windows --release
cd ../..
pwsh -File scripts/package_windows.ps1 -Version 0.1.7
```

## Known limitations

- Traditional/Simplified conversion is character-level only.
- Auto-match uses MusicBrainz metadata; no cover download in the match dialog.
- No configurable source ordering/search limit yet.
- No batch-history UI yet (individual edit/rename history remains available).
- Android/iOS remain CI-built, not device-tested.
- APE is read-only; M4A `covr` cannot store picture type/description.
