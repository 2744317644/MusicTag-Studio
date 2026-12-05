# Phase 8 Report — Integrity, Performance and Release Engineering

Date: 2026-12-05
Version: 0.1.4

## Completed

### Integrity coverage
- Corrupt audio files now have an automated test: the scan records a per-file
  failure, keeps the database usable, and recovers after the bad file is
  removed.
- Batch edits are tested with a mix of valid and corrupt files: valid files are
  written, the failing item is reported, and the corrupt file's bytes are
  unchanged.
- Database migration has unit tests for v1 → v3 and for rejecting a database
  created by a newer app version.

### Performance coverage
- A scale test scans 140 real audio files across all seven writable formats,
  checks pagination (`40 + 40`), checks incremental rescan (`skipped = 140`),
  and enforces a 30-second upper bound for the scan.
- The same test catches accidental quadratic behaviour in path tagging and
  query paging.

### UI resilience
- Added widget tests for an empty library and for a database error, ensuring a
  readable state instead of a blank page.
- Fixed a real UI defect: song subtitle separators had been corrupted to the
  Chinese character `路` instead of `·`; the editor had the same corruption.
  Added a regression test for `Sample Artist · Sample Album · FLAC`.

### Release engineering
- `scripts/verify_release.ps1` validates Windows zip contents, APK signature
  blocks, unsigned IPA structure and writes `SHA256SUMS.txt`.
- Windows packaging now includes `LICENSE` and a current Phase 1–8 `README.txt`.
- CI release job verifies bundle structure, asserts the IPA has no root
  `_CodeSignature`, and publishes `SHA256SUMS.txt` as a release asset.
- Added `docs/release.md` covering downloads, Windows portable use, Android
  install/update-key backup, iOS re-signing, source builds and limitations.
- README, architecture roadmap and release body updated to Phase 8 / 0.1.4.

## Files

- `crates/music_core/tests/integrity_perf.rs`
- `crates/music_core/src/library/db.rs`
- `apps/flutter_app/test/library_states_test.dart`
- `apps/flutter_app/lib/features/library/song_list.dart`
- `apps/flutter_app/lib/features/tag_editor/tag_editor_page.dart`
- `scripts/verify_release.ps1`
- `scripts/package_windows.ps1`
- `.github/workflows/build.yml`
- `docs/release.md`, `docs/architecture.md`, `README.md`

## Commands

```powershell
cargo test -p music_core
cd apps/flutter_app
flutter analyze
flutter test
flutter test integration_test/core_engine_test.dart -d windows
cd ../..
powershell -ExecutionPolicy Bypass -File scripts/package_windows.ps1
powershell -ExecutionPolicy Bypass -File scripts/verify_release.ps1
```

## Test results

- Rust: **45 passed** (21 unit + 3 integrity/performance + 4 rename/normalize +
  4 library + 13 tag write).
- Flutter: **33 passed** (30 existing + 3 new library state tests).
- Windows FFI integration: **10 passed**.
- `flutter analyze`: no issues.
- Windows release build and launch verified locally; packaged bundle includes
  `LICENSE` and current `README.txt`.

## Not verified

- No Android or iOS device/emulator runtime testing.
- The Windows distribution is a portable zip, not an installer; no MSI/EXE
  installer is produced.
- The scale test runs on CI hardware but does not measure a specific device's
  UI scroll performance.

## Known issues

- Mobile imports remain managed copies without write-back.
- APE is read-only; M4A `covr` cannot preserve picture type/description.
- Batch operations are capped at 500 tracks and are not resumable.
- Cover Art Archive depends on `archive.org` reachability.
- The Android signing key must be backed up; losing it prevents updates.

## Release

- Version `0.1.4`; tag `v0.1.4`.
- Commit `53d051c` passed CI run `47491826214` (Windows, Android, iOS).
- Release run `47492682139` succeeded and published
  https://github.com/2744317644/MusicTag-Studio/releases/tag/v0.1.4
- Assets:
  - `MusicTagStudio-0.1.4-android.apk` 66,739,836 B
    sha256 `4a0812e2a3ae9262b4b0120dcdf963aa66d04bd192f427c3d55fc907a6b59a34`;
    CI verified the pinned certificate
    `96F2045921399AEE667167FA611C13C0ED8050A41FB2D3E74AAD0C7010F47A5C`.
  - `MusicTagStudio-0.1.4-ios-unsigned.ipa` 10,674,678 B
    sha256 `b5aa2181c8cc071a8db283ecd7e30744a4bc9224fd9bbaf315041b0dd3bd2e57`;
    CI asserted there is no `Payload/Runner.app/_CodeSignature`.
  - `MusicTagStudio-0.1.4-windows-x64.zip` 14,482,464 B
    sha256 `8e52958bc1b6abc91c456425490b31486d39755bd826675c2b70693cda556a7e`.
  - `SHA256SUMS.txt` with all three digests.
