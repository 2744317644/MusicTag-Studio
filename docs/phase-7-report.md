# Phase 7 Report — Mobile File Access and Platform Adaptation

Date: 2026-12-05
Version: 0.1.3

## Completed

### Android SAF managed imports
- `MainActivity` registers the `com.musictagstudio.mobile_file_bridge` method
  channel.
- `copyToManagedStorage` resolves `content://` documents through
  `ContentResolver.openInputStream`, sanitizes names, avoids collisions and
  writes into app-managed storage on a background thread.
- `copyDirectoryToManagedStorage` walks a SAF tree with `DocumentsContract`,
  filters supported audio extensions, preserves relative folders, and caps the
  walk at depth 16 / 5000 files.
- No broad storage permission and no `MANAGE_EXTERNAL_STORAGE`; only the
  user-selected SAF grant is used.

### iOS security-scoped managed imports
- `AppDelegate` registers the same channel through the implicit Flutter engine
  registrar.
- Picked URLs are opened with `startAccessingSecurityScopedResource()` and
  closed immediately after copying.
- Files and directory trees are copied into app-managed storage with the same
  sanitization, collision handling and audio-extension filter.
- The original security-scoped file is never modified.

### Flutter integration
- `MobileFileBridge` wraps the method channel and is injectable for tests.
- `LibraryLocation.importsDir` points at
  `<app support>/library/imports`.
- Mobile file imports always materialize a managed copy, even if the picker
  exposed a temporary path; only the managed copy is indexed.
- Mobile folder imports copy the tree into
  `library/imports/folders/<timestamp>` and import the copied files.
- The UI reports "Imported N managed copies. The original files were not
  modified." after a mobile import.
- Settings explains the managed-copy model per platform.

### Safety
- The Rust engine only sees a normal local filesystem path, so the existing
  snapshot, temp candidate, verification, conflict detection and rollback
  pipeline applies unchanged.
- No write-back to the original SAF document or security-scoped URL is
  attempted; this avoids silent partial updates to external documents.

## Files

- `apps/flutter_app/lib/core/platform/mobile_file_bridge.dart`
- `apps/flutter_app/lib/features/library/import_actions.dart`
- `apps/flutter_app/lib/features/settings/settings_page.dart`
- `apps/flutter_app/lib/data/library_repository.dart`
- `apps/flutter_app/android/app/src/main/kotlin/com/musictagstudio/music_tag_studio/MainActivity.kt`
- `apps/flutter_app/ios/Runner/AppDelegate.swift`
- `apps/flutter_app/test/mobile_file_bridge_test.dart`
- `README.md`, `docs/architecture.md`, `.github/workflows/build.yml`

## Commands

```powershell
cargo test -p music_core
cd apps/flutter_app
flutter analyze
flutter test
flutter test integration_test/core_engine_test.dart -d windows
powershell -ExecutionPolicy Bypass -File scripts/package_windows.ps1
```

## Test results

- Rust: 40 passed (19 unit + 4 rename/normalize + 4 library + 13 tag write).
- Flutter: 30 passed (27 existing + 3 method-channel tests).
- Windows FFI integration: 10 passed.
- `flutter analyze`: no issues.
- Windows release build and launch: window title `MusicTag Studio`, process
  responding; bundle SHA-256 `38AE1468B3B80B5D1B287D1854A8EE4713785B6906880F3BAB713ECBAB15F00E`.
- GitHub Actions run `47484509260` (commit `6a01611`) compiled Android and iOS
  successfully; Windows job also passed. This validates the Kotlin and Swift
  platform-channel code compiles, not runtime behavior on a device.

## Release

- Commit `af73f6e` passed CI run `47485618686` (Windows, Android, iOS).
- Tag `v0.1.3`; release run `47486277510` succeeded and published
  https://github.com/2744317644/MusicTag-Studio/releases/tag/v0.1.3
- Assets:
  - `MusicTagStudio-0.1.3-android.apk` 66,739,836 B
    sha256 `a7aa4f228cc9900710e7c709a435fcb4fff14c5ad9e196952f8bdb60df689a89`;
    CI verified pinned certificate SHA-256
    `96F2045921399AEE667167FA611C13C0ED8050A41FB2D3E74AAD0C7010F47A5C`.
  - `MusicTagStudio-0.1.3-ios-unsigned.ipa` 10,674,260 B
    sha256 `f73f1b1a07453c4e4d0bb43803e408e82ba4712dd557a063594fd65414bf3f3d`;
    CI asserted there is no `Payload/Runner.app/_CodeSignature`.
  - `MusicTagStudio-0.1.3-windows-x64.zip` 14,481,435 B
    sha256 `8f1c09d6c6b03901247be89cd398ed32d72d583d00d1de1829ac4154eaf46f3e`.

## Not verified

- No Android device or emulator was available; SAF copy behavior is covered by
  mocked method-channel tests and CI compilation only.
- No iOS device or simulator was available; security-scoped copy behavior is
  covered by CI compilation only.
- Very large folder imports and storage-full behavior were not exercised on a
  device.

## Known issues

- Mobile imports are managed copies. Editing a mobile import does not update
  the original file in its original folder.
- There is no background/resumable copy queue; a very large selection keeps the
  progress dialog open until the native copy returns.
- APE remains read-only.
- M4A `covr` cannot preserve picture type/description.
- Batch jobs are still capped at 500 tracks and are not resumable.

## Next phase

Phase 8: broader automated/UI/integrity/performance coverage, installer polish
and final release documentation.
