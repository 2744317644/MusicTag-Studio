# MusicTag Studio — Architecture

Last updated: Phase 9 + SaltUI-inspired redesign (2026-12-05).

Principles: offline first, local first, one shared engine on every platform,
data safety over write speed.

## Layers

```text
Flutter UI (SaltUI-inspired flat surfaces, Riverpod, go_router)
        │  typed DTOs / async calls
flutter_rust_bridge (generated)
        │
Rust music_core
  ├─ metadata: Lofty read/write, artwork, normalization
  ├─ transaction: snapshot, backup, temp write, verify, atomic replace
  ├─ library: SQLite schema, scan, query, rename, history
  └─ api: FFI DTOs and entry points
        │
SQLite (rusqlite, bundled) + local audio files
```

The Flutter layer never touches audio bytes directly. It sends paths/DTOs to
Rust and renders returned rows. Online metadata is a Dart/Dio service; cached
payloads are stored through Rust SQLite FFI so the cache is shared and the tag
engine stays network-free.

## Rust modules

| Module | Responsibility |
| --- | --- |
| `api.rs` | DTOs and FFI functions; all Dart-visible types |
| `error.rs` | `CoreError` with stable `E_*` codes |
| `formats/` | extension → `AudioFormat`, supported catalog |
| `metadata/mod.rs` | `read_probe` → `AudioProbe` |
| `metadata/write.rs` | `edit_tags`, artwork ops, verification, diff |
| `metadata/normalize.rs` | whitespace/Unicode normalization, dry-run/apply |
| `transaction/` | snapshots, safe replace, rollback, conflict detection |
| `library/db.rs` | schema, migrations, folder/album/artist/genre helpers |
| `library/scan.rs` | folder scan and explicit import |
| `library/query.rs` | songs/albums/artists/genres/folders/stats/favorites, cache |
| `library/rename.rs` | template render, plan, apply, history, undo |

## Write pipeline

1. Validate path, extension and writable format.
2. Record `FileSnapshot` (size, mtime, SHA-256).
3. If `expected_sha256` is supplied and differs → `E_CONFLICT`.
4. Copy the source to a same-directory rollback file.
5. Copy to a temporary candidate with the same extension.
6. Mutate and save with Lofty; preserve tag type (ID3v2.3 stays 2.3).
7. Re-open the candidate and verify every requested field and artwork byte.
8. Re-snapshot the target; abort if it changed while writing.
9. Rename candidate over target with retries.
10. Re-read the final file; restore rollback on any failure.
11. Optionally copy a persistent backup and return a diff/report.

Batch operations run the same pipeline per file. One failure is reported and
does not silently claim success for the rest.

## SQLite schema (version 3)

Core tables: `folders`, `albums`, `artists`, `genres`, `music_files`,
`file_artists`, `file_genres`, `favorites`.

History/operations: `scan_history`, `edit_history`, `rename_history`,
`batch_jobs`, `online_cache`, `app_settings`.

`music_files.path` is unique. Multi-value artists/genres go through junction
tables with positions. Rename history stores old/new paths and status; edit
history stores pre-edit transaction IDs, backup paths and post-edit SHA-256.
Undo only proceeds when the current hash matches the recorded post-edit hash.

Migrations are applied by `PRAGMA user_version` in `library/db.rs`.

## Flutter structure

- `lib/app/` — theme, theme controller, go_router shell, destinations.
- `lib/core/` — `CoreEngine`, file picker abstraction, formatters.
- `lib/data/library_repository.dart` — repository interface + Rust impl and
  Riverpod providers (`statsProvider`, `songsProvider`, revision notifier).
- `lib/data/online/` — MusicBrainz/CAA HTTP client, settings, throttling,
  cache adapter.
- `lib/features/` — home, library list/collections, tag editor, batch page,
  search, settings, diagnostics.
- Desktop shell: 252 px sidebar + content + inspector at ≥1240 px.
- Mobile shell: bottom navigation.
- `lib/features/workspace/` — folder-first desktop workspace: menu bar,
  toolbar, embedded `TagEditorPage`, dense sortable table, filter/status bars,
  batch menu (auto-match, lyrics/LRC, covers, filename-to-tags, T/S, clear).
- `lib/data/local_tools.dart` — local batch lyric/cover/filename/T-S tools with
  verified backups; `chinese_variants.dart` is the MIT-safe character map.
- `lib/features/workspace/auto_match_dialog.dart` — opt-in MusicBrainz
  matching with explicit preview/apply; never auto-writes.

## Safety rules

- Never write without a snapshot and a rollback copy.
- Never overwrite a target whose hash changed after inspection.
- Never silently drop unsupported fields; return an explicit error.
- Keep unknown frames untouched.
- Verify after write, then read again for the UI result.
- Backups and history are usable for undo; conflicts are surfaced.

## Platform boundaries

- Windows: full filesystem paths; verified locally.
- Android: pickers return SAF `content://` handles. `MainActivity` copies the
  selection through `ContentResolver` into `library/imports/` and returns real
  paths to Rust. A folder tree is walked with `DocumentsContract`, filtered to
  supported audio extensions, and copied with relative paths preserved. No
  `MANAGE_EXTERNAL_STORAGE` or broad storage permission is requested.
- iOS: `AppDelegate` registers the same MethodChannel, uses
  `startAccessingSecurityScopedResource()` for picked URLs, copies files and
  directory trees into `library/imports/`, and releases the scope immediately.
- The engine edits the managed copy. Original SAF documents / security-scoped
  files are not modified, and there is no in-place write-back yet. The UI states
  this explicitly after import.
- Android/iOS builds are produced by GitHub Actions; no local device testing.

## Format boundaries

MP3/FLAC/M4A/OGG/OPUS/WAV/AAC are writable. APE is read-only. M4A `covr`
cannot store picture type or description; those are reported as `Other`/empty
after a round trip. ID3v1-only MP3 files receive a new ID3v2 tag.

## Online metadata

- MusicBrainz: `recording` search, Lucene query, score ordering.
- Cover Art Archive: release image lists, front-first.
- Cache: SQLite `online_cache`, 7 days (search) / 30 days (covers).
- Throttle: at least 1 second between requests.
- Providers are off by default.
- No automatic writes: results are staged in the editor for review.

## Roadmap

- Phase 1 — foundation, FFI, themes, navigation, pickers. Done.
- Phase 2 — MP3/FLAC/M4A tags and artwork. Done.
- Phase 3 — SQLite library, scan, browse/search. Done.
- Phase 4 — editor, batch edit, history/undo. Done.
- Phase 5 — MusicBrainz/CAA, cache, throttling. Done.
- Phase 6 — template rename, normalization, batch covers. Done.
- Phase 7 — Windows/Android/iOS adaptation, SAF/security-scoped managed
  imports, platform channels. Done (device testing pending).
- Phase 8 — integrity/performance coverage, release verification, portable
  packaging and release documentation. Done (installer binary deferred;
  portable zip is the supported Windows distribution).
- Phase 9 — folder-first editing workspace modelled on the reference app:
  menu/toolbar, permanent editor, dense table, batch auto-match, lyrics/LRC,
  cover extraction, filename-to-tags, T/S conversion, clear tags. Done.
- SaltUI-inspired redesign — flat neutral canvas, blue highlight, compact
  14 sp typography, hairline cards and capsule primary actions. Translated
  from [Moriafly/SaltUI](https://github.com/Moriafly/SaltUI) (Apache-2.0);
  no Compose code is linked. Done.
