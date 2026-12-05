//! Phase 8 integrity and scale checks on real audio samples.
//!
//! These tests are deliberately generous with time limits so they remain stable
//! on CI, while still catching accidental quadratic behaviour or unbounded work.

use std::fs;
use std::path::{Path, PathBuf};
use std::time::{Duration, Instant};

use music_core::api::{BatchEditRequest, TagFieldValue};
use music_core::library;

const SAMPLES: [&str; 7] = [
    "silence.mp3",
    "silence.flac",
    "silence.m4a",
    "silence.ogg",
    "silence.opus",
    "silence.wav",
    "silence.aac",
];

fn sample(name: &str) -> PathBuf {
    Path::new(env!("CARGO_MANIFEST_DIR"))
        .join("../../test_assets/samples")
        .join(name)
}

fn field(name: &str, value: &str) -> TagFieldValue {
    TagFieldValue {
        field: name.to_string(),
        values: vec![value.to_string()],
    }
}

#[test]
fn scans_and_pages_a_hundred_and_forty_real_tracks() {
    let dir = tempfile::tempdir().unwrap();
    let music = dir.path().join("music");
    fs::create_dir_all(&music).unwrap();

    for sample_name in SAMPLES {
        let extension = Path::new(sample_name)
            .extension()
            .and_then(|value| value.to_str())
            .unwrap();
        for index in 0..20 {
            let target = music.join(format!("copy-{index:02}.{extension}"));
            fs::copy(sample(sample_name), target).unwrap();
        }
    }

    let db = dir.path().join("library.sqlite3");
    let artwork = dir.path().join("artwork");
    let started = Instant::now();
    let report = library::scan_folder(&db, &music, &artwork, false).unwrap();
    let elapsed = started.elapsed();

    assert_eq!(report.failed, 0);
    assert_eq!(report.added, 140);
    assert!(
        elapsed < Duration::from_secs(30),
        "scan of 140 files took {elapsed:?}"
    );

    let stats = library::stats(&db).unwrap();
    assert_eq!(stats.track_count, 140);
    assert!(stats.total_bytes > 0);

    let first = library::songs(&db, Some("copy-"), "title", false, None, 40, 0).unwrap();
    assert_eq!(first.total, 140);
    assert_eq!(first.items.len(), 40);
    let second = library::songs(&db, Some("copy-"), "title", false, None, 40, 40).unwrap();
    assert_eq!(second.items.len(), 40);
    assert_ne!(first.items[0].id, second.items[0].id);

    // A no-op rescan must stay incremental and not rewrite every row.
    let second_scan = library::scan_folder(&db, &music, &artwork, false).unwrap();
    assert_eq!(second_scan.added, 0);
    assert_eq!(second_scan.skipped, 140);
}

#[test]
fn corrupt_audio_fails_without_damaging_the_library() {
    let dir = tempfile::tempdir().unwrap();
    let music = dir.path().join("music");
    fs::create_dir_all(&music).unwrap();
    fs::write(music.join("broken.mp3"), b"this is not an audio file").unwrap();
    fs::copy(sample("silence.mp3"), music.join("valid.mp3")).unwrap();

    let db = dir.path().join("library.sqlite3");
    let artwork = dir.path().join("artwork");
    let report = library::scan_folder(&db, &music, &artwork, false).unwrap();
    assert_eq!(report.added, 1);
    assert_eq!(report.failed, 1);
    assert!(report
        .errors
        .iter()
        .any(|error| error.contains("broken.mp3")));

    let stats = library::stats(&db).unwrap();
    assert_eq!(stats.track_count, 1);

    fs::remove_file(music.join("broken.mp3")).unwrap();
    let repaired = library::scan_folder(&db, &music, &artwork, false).unwrap();
    assert_eq!(repaired.failed, 0);
    assert_eq!(library::stats(&db).unwrap().track_count, 1);
}

#[test]
fn batch_edit_keeps_valid_files_when_one_item_fails() {
    let dir = tempfile::tempdir().unwrap();
    let mp3 = dir.path().join("one.mp3");
    let flac = dir.path().join("two.flac");
    let broken = dir.path().join("three.ogg");
    fs::copy(sample("silence.mp3"), &mp3).unwrap();
    fs::copy(sample("silence.flac"), &flac).unwrap();
    fs::write(&broken, b"not an ogg file").unwrap();
    let broken_before = fs::read(&broken).unwrap();

    let report = music_core::metadata::batch::batch_edit(&BatchEditRequest {
        paths: vec![
            mp3.to_string_lossy().into(),
            broken.to_string_lossy().into(),
            flac.to_string_lossy().into(),
        ],
        updates: vec![field("title", "Batch Survivor")],
        artwork: Vec::new(),
        create_backup: false,
        backup_dir: None,
        dry_run: false,
    });

    assert_eq!(report.requested, 3);
    assert_eq!(report.succeeded, 2);
    assert_eq!(report.failed, 1);
    let failure = report.items.iter().find(|item| !item.success).unwrap();
    assert!(failure.error.as_deref().unwrap_or("").contains("E_"));
    assert_eq!(fs::read(&broken).unwrap(), broken_before);

    for path in [&mp3, &flac] {
        let probe = music_core::metadata::read_probe(path).unwrap();
        assert_eq!(probe.title.as_deref(), Some("Batch Survivor"));
    }
}
