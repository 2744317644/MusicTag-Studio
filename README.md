# MusicTag Studio

[![Build](https://github.com/2744317644/MusicTag-Studio/actions/workflows/build.yml/badge.svg)](https://github.com/2744317644/MusicTag-Studio/actions/workflows/build.yml)
[![Release](https://img.shields.io/github/v/release/2744317644/MusicTag-Studio)](https://github.com/2744317644/MusicTag-Studio/releases/latest)
[![License: MIT](https://img.shields.io/badge/License-MIT-blue.svg)](LICENSE)

A local-first, cross-platform music tag editor and library manager for
Windows 10/11, Android and iOS. Music never leaves the device unless you
explicitly enable an online metadata provider.

- **Flutter + Dart** - one SaltUI-inspired UI for desktop and mobile.
- **Rust `music_core`** - Lofty-based tag/artwork I/O, transactional file
  writes, SQLite library and batch operations.
- **flutter_rust_bridge** - typed FFI between Dart and Rust.
- **SQLite (`rusqlite`, bundled)** - library index, aggregates, edit and
  rename history, online cache.
- **Offline first** - editing, scanning, searching and batch tools need no
  network. MusicBrainz and Cover Art Archive are opt-in.

## Status

**Phases 1-8 plus the folder-first editing workspace are implemented and
tested.** Windows is built and launched locally; Android and iOS are built by
GitHub Actions on Linux/macOS runners.

| Area | Status |
| --- | --- |
| Windows build and real window launch | Verified locally |
| Android APK / unsigned iOS IPA | Built in CI; not device-tested |
| Android SAF / iOS security-scoped managed imports | Implemented; CI-compiled only |
| MP3 / FLAC / M4A / OGG / OPUS / WAV / AAC tag and artwork writes | Tested with real samples |
| Folder-first workspace, dense table, embedded editor | Implemented and tested |
| SaltUI-inspired design system (flat surfaces, blue highlight, capsule actions) | Implemented; Windows verified |
| Single-track editor, batch edit, verified history/undo | Tested |
| SQLite library, incremental scan, search, aggregates | Tested |
| Template batch rename with DB update and undo | Tested |
| Metadata normalization and batch front cover | Tested |
| Batch auto-match, lyrics/LRC, cover extraction, filename-to-tags, T/S conversion, clear tags | Implemented and tested |
| MusicBrainz + Cover Art Archive search, cache and throttling | Tested; archive.org reachability varies |
| Simplified Chinese + English UI, language switch | Tested |
| Safe write pipeline: snapshot, backup, verify, conflict detection | Tested |

> Android/iOS artifacts are produced by GitHub Actions. This machine has no
> Android SDK or macOS, so device install/interaction is not verified locally.
> The iOS artifact is an **unsigned IPA** and must be re-signed by you.

## Download

From [Releases](https://github.com/2744317644/MusicTag-Studio/releases/latest):

- `MusicTagStudio-*-windows-x64.zip` - unzip and run `music_tag_studio.exe`.
- `MusicTagStudio-*-android.apk` - signed with the project's pinned release key.
- `MusicTagStudio-*-ios-unsigned.ipa` - unsigned; re-sign with your Apple
  developer certificate before installing.

The Windows bundle already contains the MSVC runtime. **Do not** move the exe
out of its folder; Flutter assets are resolved relative to it.

![MusicTag Studio on Windows](docs/screenshots/windows-saltui.png)

## Features

### Folder-first workspace
- Open a music folder and work directly on its files, with an optional SQLite
  index for fast browsing and search.
- Menu bar, toolbar, permanent left tag editor, dense sortable table, filter
  and status bars.
- Multi-select, column configuration, inline editing and batch actions.

### Library
- Import files or scan folders into a SQLite index.
- Incremental rescans skip unchanged files (size + mtime).
- Browse All Songs, Albums, Artists, Genres, Folders, Recently Added,
  Recently Edited and Favorites.
- Search, sort, aggregate by album/artist/genre, favorite toggles.
- Missing files are pruned; artwork is cached next to the database.

### Mobile file access
- Android uses the Storage Access Framework picker; iOS uses
  UIDocumentPicker / Files with security-scoped URLs.
- Both platforms copy the selection into app-managed storage
  (`library/imports/`) before indexing, so the Rust engine always reads and
  writes a verified local path. Original documents are never modified.
- Folder picks preserve relative paths and are imported as managed copies.
- No broad storage permission and no `MANAGE_EXTERNAL_STORAGE`; only the
  user-selected SAF grant is used.

### Editing
- Single-track editor with only-changed-field writes.
- Batch edit up to 500 tracks with dry-run preview.
- Artwork add / replace / remove, plus batch front-cover application.
- Verified edit history with backup restore and conflict checks.
- Clear all writable tags with a verified backup.

### Organization and batch tools
- Template-based rename preview: `%artist%/%album%/%track2% - %title%`.
- Sanitization, Windows reserved names, collision detection.
- Rename updates SQLite atomically and records undo history.
- Normalization: trim, collapse spaces, remove zero-width chars, capitalize
  words. Preview before applying.
- Export lyrics to `.lrc`, import LRC into tags, extract embedded covers to
  PNG/JPEG, and derive tags from filenames.
- Traditional/Simplified Chinese conversion for tag fields (in-repo character
  map, no GPL dependency).
- Optional batch auto-match through MusicBrainz with preview and explicit
  apply.

### Online metadata (opt-in)
- MusicBrainz recording search with score ordering.
- Cover Art Archive covers and image downloads.
- 1 request/second throttle, 7-day search cache, 30-day cover cache.
- Both providers are **off by default**; enabling them is explicit.

## Supported formats

| Format | Tags | Artwork | Notes |
| --- | --- | --- | --- |
| MP3 | ID3v2 / ID3v1 | Yes | ID3v2.3 preserved; ID3v1-only files get an ID3v2 tag |
| FLAC | Vorbis Comments | Yes | |
| M4A | MP4 ilst | Yes | `covr` cannot store picture type/description |
| OGG | Vorbis Comments | Yes | |
| OPUS | Vorbis Comments | Yes | |
| WAV | RIFF INFO / ID3v2 | Yes | |
| AAC (ADTS) | ID3v2 | Yes | |
| APE | APEv2 | Read only | Writing not implemented |

Unknown frames and unselected fields are preserved. Unsupported fields are
rejected rather than silently dropped.

## Safety model

Every write follows the same pipeline:

1. Snapshot path, size, mtime and SHA-256.
2. Copy the original to a same-directory rollback file.
3. Copy to a temporary candidate, mutate with Lofty.
4. Re-read and verify text fields, artwork bytes and structure.
5. Confirm the target hash has not changed (external-edit detection).
6. Atomically replace the target and re-read it.
7. Optionally keep a persistent backup and record history.

Failures restore the rollback copy. Stale expected hashes return
`E_CONFLICT` without touching the file.

## Project layout

```text
apps/flutter_app/          Flutter UI, generated Rust bindings, integration tests
  lib/app/                 theme, router, shell, locale
  lib/core/                engine interface, platform file access, formatters
  lib/data/                SQLite repository, online metadata, local batch tools
  lib/features/            workspace/home/library/editor/batch/search/settings
  lib/src/rust/            flutter_rust_bridge generated code (do not edit)
  rust_builder/            cargokit plugin project
  test/                    unit and widget tests
  integration_test/        real FFI tests on Windows
crates/music_core/         Rust core: tags, artwork, transaction, SQLite, scan,
                           query, rename, normalize
scripts/                   test asset generation, Windows packaging, capture
test_assets/samples/       7 real audio samples + PNG/JPEG covers
docs/                      architecture and per-phase reports
.github/workflows/         Windows / Android / iOS build and Release
```

## Build

### Windows

Requirements: Flutter 3.47+, Visual Studio 2026 with the Desktop C++ workload,
Rust 1.85+ with `x86_64-pc-windows-msvc`.

```powershell
cd apps/flutter_app
flutter pub get
flutter build windows --release
cd ../..
pwsh -File scripts/package_windows.ps1 -Version 0.2.0
```

The bundle is written to `dist/MusicTagStudio-<version>-windows-x64.zip`.

### Android

```bash
cd apps/flutter_app
flutter build apk --release
```

CI injects the pinned signing key from repository secrets
(`ANDROID_KEYSTORE_BASE64`, `ANDROID_KEYSTORE_PASSWORD`,
`ANDROID_KEY_ALIAS`, `ANDROID_KEY_PASSWORD`). The CI step verifies the APK
certificate SHA-256 against the pinned fingerprint.

### iOS

```bash
cd apps/flutter_app
flutter build ios --release --no-codesign
```

CI packages `Runner.app` into `Payload/` and produces an unsigned IPA.

## Test

```powershell
cargo test -p music_core                       # 46 tests
cd apps/flutter_app
flutter analyze
flutter test                                   # 46 widget/unit tests
flutter test integration_test/core_engine_test.dart -d windows  # 12 FFI tests
```

The integration suite creates real MP3/WAV files, writes tags and artwork
through FFI, scans a real SQLite library, renames on disk, normalizes tags,
exports lyrics/covers, parses filenames and runs the transactional storage
self-test.

## CI and releases

- `.github/workflows/build.yml` builds Windows, Android and unsigned iOS on
  every push.
- Pushing a `v*` tag creates a GitHub Release with all three artifacts.
- Android signatures are checked in CI; iOS packaging asserts that the app is
  unsigned.

## Known limitations

- Android/iOS import a **managed copy** into app storage. In-place write-back
  to the original SAF document or security-scoped URL is not implemented, so a
  mobile import does not update the file in its original folder.
- The iOS folder picker depends on the system document picker; very large
  folders are copied before indexing and can take time.
- APE is read-only.
- M4A `covr` cannot preserve picture type/description.
- Cover Art Archive downloads depend on `archive.org` reachability.
- Online matching uses MusicBrainz score ordering without acoustic
  fingerprinting.
- Traditional/Simplified conversion is character-level and does not handle
  regional word differences.
- The Android/iOS artifacts are CI-built but not device-tested.
- Batch operations are capped at 500 tracks; `batch_jobs` is not yet used for
  resumable jobs.

## Documentation

- [Architecture](docs/architecture.md)
- [SaltUI-inspired design](docs/saltui-design.md)
- [Release and installation guide](docs/release.md)
- [Phase 9 report](docs/phase-9-report.md)
- [Phase 8 report](docs/phase-8-report.md)
- [Phase 7 report](docs/phase-7-report.md)
- [Phase 6 report](docs/phase-6-report.md)

## License

MIT - see [LICENSE](LICENSE).
