//! Real-file integration tests for the Phase 2 tag/artwork writer.
//!
//! The fixtures are actual audio files encoded by FFmpeg (via PyAV), stored in
//! `test_assets/samples` (MP3/FLAC/M4A/OGG/OPUS/WAV/AAC), plus DSD-free APEv2
//! coverage deferred until an encoder fixture is available.

use std::fs;
use std::path::{Path, PathBuf};

use lofty::config::WriteOptions;
use lofty::file::{AudioFile, TaggedFileExt};
use lofty::probe::Probe;
use lofty::tag::{Accessor, ItemKey, ItemValue, Tag, TagItem, TagType};
use music_core::api::{ArtworkEdit, BatchEditRequest, TagEditRequest, TagFieldValue};
use music_core::error::CoreError;
use music_core::library::history::{list_history, record_edit, undo_edit};
use music_core::metadata::batch::batch_edit;
use music_core::metadata::read_probe;
use music_core::metadata::write::edit_tags;
use music_core::transaction;
use tempfile::TempDir;

fn samples_dir() -> PathBuf {
    Path::new(env!("CARGO_MANIFEST_DIR"))
        .join("../../test_assets/samples")
        .canonicalize()
        .expect("test_assets/samples must exist")
}

struct Fixture {
    _dir: TempDir,
    path: PathBuf,
}

impl Fixture {
    fn new(name: &str) -> Self {
        let dir = tempfile::tempdir().expect("temp dir");
        let target = dir.path().join(name);
        fs::copy(samples_dir().join(name), &target).expect("copy sample");
        Self {
            _dir: dir,
            path: target,
        }
    }

    fn path_string(&self) -> String {
        self.path.to_string_lossy().to_string()
    }
}

fn field(name: &str, value: &str) -> TagFieldValue {
    TagFieldValue {
        field: name.to_string(),
        values: vec![value.to_string()],
    }
}

fn multi(name: &str, values: &[&str]) -> TagFieldValue {
    TagFieldValue {
        field: name.to_string(),
        values: values.iter().map(|value| value.to_string()).collect(),
    }
}

fn picture() -> ArtworkEdit {
    let data = fs::read(samples_dir().join("cover.png")).expect("cover.png");
    ArtworkEdit {
        op: "add".to_string(),
        index: 0,
        picture_type: "CoverFront".to_string(),
        mime_type: "image/png".to_string(),
        description: "front cover".to_string(),
        data,
    }
}

fn request(fixture: &Fixture) -> TagEditRequest {
    TagEditRequest {
        path: fixture.path_string(),
        expected_sha256: None,
        updates: Vec::new(),
        artwork: Vec::new(),
        create_backup: false,
        backup_dir: None,
    }
}

#[test]
fn mp3_full_roundtrip_with_multivalue_and_artwork() {
    let fixture = Fixture::new("silence.mp3");
    let mut edit = request(&fixture);
    edit.updates = vec![
        field("title", "夜曲 Nocturne"),
        multi("artist", &["Artist A", "Artist B"]),
        field("album", "Midnight Sessions"),
        field("album_artist", "Various Artists"),
        multi("genre", &["Rock", "Pop"]),
        field("year", "2024"),
        field("track_number", "3"),
        field("track_total", "12"),
        field("disc_number", "1"),
        field("disc_total", "2"),
        field("composer", "Composer C"),
        field("conductor", "Conductor D"),
        field("publisher", "Label E"),
        field("copyright", "© 2024 Label E"),
        field("comment", "Rendered with PyAV"),
        field("lyrics", "第一行歌词\nsecond line"),
        field("bpm", "128"),
        field("isrc", "USABC2400001"),
        field("compilation", "1"),
        field("grouping", "Suite"),
        field("encoder", "MusicTag Studio"),
    ];
    edit.artwork = vec![picture()];

    let result = edit_tags(&edit).expect("mp3 write should succeed");
    assert!(result.verified);
    assert!(result.artwork_changed);
    assert!(!result.diffs.is_empty());

    let probe = music_core::metadata::read_probe(&fixture.path).expect("read back");
    assert_eq!(probe.title.as_deref(), Some("夜曲 Nocturne"));
    assert_eq!(probe.artist.as_deref(), Some("Artist A; Artist B"));
    assert_eq!(probe.genre.as_deref(), Some("Rock; Pop"));
    assert_eq!(probe.album.as_deref(), Some("Midnight Sessions"));
    assert_eq!(probe.album_artist.as_deref(), Some("Various Artists"));
    assert_eq!(probe.track_number, Some(3));
    assert_eq!(probe.track_total, Some(12));
    assert_eq!(probe.disc_number, Some(1));
    assert_eq!(probe.disc_total, Some(2));
    assert_eq!(probe.year, Some(2024));
    assert_eq!(probe.lyrics.as_deref(), Some("第一行歌词\nsecond line"));
    assert_eq!(probe.bpm, Some(128));
    assert_eq!(probe.isrc.as_deref(), Some("USABC2400001"));
    assert_eq!(probe.compilation, Some(true));
    assert_eq!(probe.grouping.as_deref(), Some("Suite"));

    assert_eq!(probe.artwork.len(), 1);
    let art = &probe.artwork[0];
    assert_eq!(art.picture_type, "CoverFront");
    assert_eq!(art.mime_type, "image/png");
    assert_eq!(art.description, "front cover");
    let expected_cover = fs::read(samples_dir().join("cover.png")).unwrap();
    let read_back =
        music_core::metadata::write::read_artwork(&fixture.path, 0).expect("read artwork");
    assert_eq!(read_back, expected_cover);
}

#[test]
fn flac_preserves_unknown_vorbis_field_and_multivalue_artist() {
    let fixture = Fixture::new("silence.flac");

    // Seed a custom field that the writer knows nothing about.
    let tagged = Probe::open(&fixture.path)
        .unwrap()
        .guess_file_type()
        .unwrap()
        .read()
        .unwrap();
    let mut tagged = tagged;
    let tag = tagged.primary_tag_mut().expect("flac tag");
    tag.insert(TagItem::new(
        ItemKey::Mood,
        ItemValue::Text("calm".to_string()),
    ));
    tagged
        .save_to_path(&fixture.path, WriteOptions::default())
        .unwrap();

    let mut edit = request(&fixture);
    edit.updates = vec![
        field("title", "FLAC title"),
        multi("artist", &["One", "Two"]),
        multi("genre", &["Ambient", "Downtempo"]),
    ];
    edit.artwork = vec![picture()];

    edit_tags(&edit).expect("flac write should succeed");
    let probe = music_core::metadata::read_probe(&fixture.path).unwrap();
    assert_eq!(probe.title.as_deref(), Some("FLAC title"));
    assert_eq!(probe.artist.as_deref(), Some("One; Two"));
    assert_eq!(probe.genre.as_deref(), Some("Ambient; Downtempo"));
    assert_eq!(probe.artwork.len(), 1);
    assert!(
        probe
            .extra_tags
            .iter()
            .any(|pair| pair.raw_key == "MOOD" && pair.value == "calm"),
        "unrelated Vorbis field must survive: {:?}",
        probe.extra_tags
    );
}

#[test]
fn m4a_replace_artwork_and_remove_it_again() {
    let fixture = Fixture::new("silence.m4a");

    let mut add = request(&fixture);
    add.updates = vec![field("title", "M4A title")];
    add.artwork = vec![picture()];
    edit_tags(&add).expect("m4a add artwork");

    let mut replace = request(&fixture);
    let jpeg = fs::read(samples_dir().join("cover.jpg")).unwrap();
    replace.artwork = vec![ArtworkEdit {
        op: "replace".to_string(),
        index: 0,
        picture_type: "CoverBack".to_string(),
        mime_type: "".to_string(),
        description: "back cover".to_string(),
        data: jpeg.clone(),
    }];
    let result = edit_tags(&replace).expect("m4a replace artwork");
    assert!(result.verified);

    let probe = music_core::metadata::read_probe(&fixture.path).unwrap();
    assert_eq!(probe.title.as_deref(), Some("M4A title"));
    assert_eq!(probe.artwork.len(), 1);
    // MP4 `covr` stores only bytes + MIME; per-picture type/description are
    // not representable, so Lofty reports `Other` after a round-trip.
    assert_eq!(probe.artwork[0].picture_type, "Other");
    assert_eq!(probe.artwork[0].mime_type, "image/jpeg");
    assert!(probe.artwork[0].description.is_empty());
    assert_eq!(
        music_core::metadata::write::read_artwork(&fixture.path, 0).unwrap(),
        jpeg
    );

    let mut clear = request(&fixture);
    clear.artwork = vec![ArtworkEdit {
        op: "clear".to_string(),
        index: 0,
        picture_type: String::new(),
        mime_type: String::new(),
        description: String::new(),
        data: Vec::new(),
    }];
    edit_tags(&clear).expect("m4a clear artwork");
    let probe = music_core::metadata::read_probe(&fixture.path).unwrap();
    assert!(probe.artwork.is_empty());
    assert_eq!(probe.title.as_deref(), Some("M4A title"));
}

#[test]
fn stale_expected_hash_aborts_without_touching_the_file() {
    let fixture = Fixture::new("silence.flac");
    let before = transaction::file_snapshot(&fixture.path).unwrap();

    let mut edit = request(&fixture);
    edit.expected_sha256 = Some("0".repeat(64));
    edit.updates = vec![field("title", "should not be written")];

    let error = edit_tags(&edit).expect_err("stale hash must conflict");
    assert!(matches!(error, CoreError::Conflict(_)), "got {error:?}");

    let after = transaction::file_snapshot(&fixture.path).unwrap();
    assert_eq!(before.sha256, after.sha256);
    assert_eq!(before.size, after.size);
}

#[test]
fn unsupported_format_and_unknown_fields_are_rejected() {
    let dir = tempfile::tempdir().unwrap();
    let ape = dir.path().join("silence.ape");
    // Only the extension is inspected before the write is rejected, so the
    // payload can be any existing audio file.
    fs::copy(samples_dir().join("silence.flac"), &ape).unwrap();

    let request = TagEditRequest {
        path: ape.to_string_lossy().to_string(),
        expected_sha256: None,
        updates: vec![field("title", "x")],
        artwork: Vec::new(),
        create_backup: false,
        backup_dir: None,
    };
    let error = edit_tags(&request).expect_err("ape write disabled");
    assert!(matches!(error, CoreError::UnsupportedFormat(_)));

    let fixture = Fixture::new("silence.mp3");
    let mut unknown = request_for(&fixture);
    unknown.updates = vec![field("mood", "calm")];
    let error = edit_tags(&unknown).expect_err("unknown field");
    assert!(matches!(error, CoreError::InvalidArgument(_)));
}

#[test]
fn preserves_id3v23_when_the_source_uses_it() {
    let fixture = Fixture::new("silence.mp3");
    let tagged = Probe::open(&fixture.path)
        .unwrap()
        .guess_file_type()
        .unwrap()
        .read()
        .unwrap();
    tagged
        .save_to_path(&fixture.path, WriteOptions::default().use_id3v23(true))
        .unwrap();
    let original = fs::read(&fixture.path).unwrap();
    assert_eq!(&original[..3], b"ID3");
    assert_eq!(original[3], 3, "fixture must start as ID3v2.3");

    let mut edit = request(&fixture);
    edit.updates = vec![field("title", "Still v2.3")];
    edit_tags(&edit).expect("write id3v2.3");

    let written = fs::read(&fixture.path).unwrap();
    assert_eq!(&written[..3], b"ID3");
    assert_eq!(written[3], 3, "ID3v2.3 must not be upgraded to v2.4");
    assert_eq!(
        music_core::metadata::read_probe(&fixture.path)
            .unwrap()
            .title
            .as_deref(),
        Some("Still v2.3")
    );
}

#[test]
fn creates_a_verified_backup_before_replacing() {
    let fixture = Fixture::new("silence.flac");
    let backup_dir = tempfile::tempdir().unwrap();
    let original = fs::read(&fixture.path).unwrap();

    let mut edit = request(&fixture);
    edit.updates = vec![field("title", "with backup")];
    edit.create_backup = true;
    edit.backup_dir = Some(backup_dir.path().to_string_lossy().to_string());

    let result = edit_tags(&edit).expect("backup write");
    let backup_path = result.backup_path.expect("backup path");
    let backup = fs::read(&backup_path).expect("backup exists");
    assert_eq!(backup, original);
    assert_eq!(
        music_core::metadata::read_probe(&fixture.path)
            .unwrap()
            .title
            .as_deref(),
        Some("with backup")
    );
}

#[test]
fn mp3_preserves_unselected_fields_unknown_frames_and_cover() {
    let fixture = Fixture::new("silence.mp3");

    // Seed a title, album, an unrelated frame and a cover through Lofty.
    let mut tagged = Probe::open(&fixture.path)
        .unwrap()
        .guess_file_type()
        .unwrap()
        .read()
        .unwrap();
    let tag = tagged.primary_tag_mut().unwrap();
    tag.insert_text(ItemKey::TrackTitle, "Original title".to_string());
    tag.insert_text(ItemKey::AlbumTitle, "Keep this album".to_string());
    tag.insert(TagItem::new(
        ItemKey::Mood,
        ItemValue::Text("nocturnal".to_string()),
    ));
    let cover = fs::read(samples_dir().join("cover.png")).unwrap();
    tag.push_picture(
        lofty::picture::Picture::unchecked(cover.clone())
            .pic_type(lofty::picture::PictureType::CoverFront)
            .mime_type(lofty::picture::MimeType::Png)
            .build(),
    );
    tagged
        .save_to_path(&fixture.path, WriteOptions::default())
        .unwrap();

    let mut edit = request(&fixture);
    edit.updates = vec![field("title", "New title")];
    edit_tags(&edit).expect("edit only the title");

    let probe = music_core::metadata::read_probe(&fixture.path).unwrap();
    assert_eq!(probe.title.as_deref(), Some("New title"));
    assert_eq!(probe.album.as_deref(), Some("Keep this album"));
    assert_eq!(probe.artwork.len(), 1);
    assert!(
        probe
            .extra_tags
            .iter()
            .any(|pair| pair.value == "nocturnal" && pair.raw_key == "TMOO"),
        "unknown ID3 frame must survive: {:?}",
        probe.extra_tags
    );
    assert_eq!(
        music_core::metadata::write::read_artwork(&fixture.path, 0).unwrap(),
        cover
    );
}

#[test]
fn upgrades_an_id3v1_only_file_with_a_writable_id3v2_tag() {
    let fixture = Fixture::new("silence.mp3");
    TagType::Id3v2
        .remove_from_path(&fixture.path, WriteOptions::default())
        .unwrap();
    let mut tagged = Probe::open(&fixture.path)
        .unwrap()
        .guess_file_type()
        .unwrap()
        .read()
        .unwrap();
    tagged.clear();
    let mut id3v1 = Tag::new(TagType::Id3v1);
    id3v1.set_title("Legacy title".to_string());
    tagged.insert_tag(id3v1);
    tagged
        .save_to_path(&fixture.path, WriteOptions::default())
        .unwrap();

    let before = music_core::metadata::read_probe(&fixture.path).unwrap();
    assert_eq!(before.tag_types, vec!["Id3v1".to_string()]);
    assert!(before
        .warnings
        .iter()
        .any(|warning| warning.contains("ID3v1")));

    let mut edit = request(&fixture);
    edit.updates = vec![field("title", "Upgraded title")];
    let result = edit_tags(&edit).expect("id3v1 upgrade");
    assert!(result.verified);

    let after = music_core::metadata::read_probe(&fixture.path).unwrap();
    assert_eq!(after.title.as_deref(), Some("Upgraded title"));
    assert!(after.tag_types.iter().any(|tag| tag == "Id3v2"));
}

#[test]
fn multi_value_artists_roundtrip_where_the_format_allows_it() {
    for sample in [
        "silence.mp3",
        "silence.flac",
        "silence.m4a",
        "silence.ogg",
        "silence.opus",
        "silence.wav",
        "silence.aac",
    ] {
        let fixture = Fixture::new(sample);
        let mut edit = request(&fixture);
        edit.updates = vec![multi("artist", &["Alpha", "Beta"])];
        edit_tags(&edit).unwrap_or_else(|error| panic!("{sample}: {error}"));

        let probe = music_core::metadata::read_probe(&fixture.path)
            .unwrap_or_else(|error| panic!("{sample}: {error}"));
        assert_eq!(probe.artist.as_deref(), Some("Alpha; Beta"), "{sample}");
    }
}

#[test]
fn artwork_roundtrip_in_every_writable_format() {
    let cover = fs::read(samples_dir().join("cover.png")).expect("cover.png");
    for sample in [
        "silence.mp3",
        "silence.flac",
        "silence.m4a",
        "silence.ogg",
        "silence.opus",
        "silence.wav",
        "silence.aac",
    ] {
        let fixture = Fixture::new(sample);
        let mut edit = request(&fixture);
        edit.artwork = vec![picture()];
        edit_tags(&edit).unwrap_or_else(|error| panic!("{sample}: {error}"));

        let probe = read_probe(&fixture.path).unwrap_or_else(|error| panic!("{sample}: {error}"));
        assert_eq!(probe.artwork.len(), 1, "{sample}");
        let bytes = music_core::metadata::write::read_artwork(&fixture.path, 0)
            .unwrap_or_else(|error| panic!("{sample}: {error}"));
        assert_eq!(bytes, cover, "{sample}");
        if sample != "silence.m4a" {
            assert_eq!(probe.artwork[0].picture_type, "CoverFront", "{sample}");
        }
    }
}

#[test]
fn core_fields_roundtrip_in_every_writable_format() {
    for sample in [
        "silence.mp3",
        "silence.flac",
        "silence.m4a",
        "silence.ogg",
        "silence.opus",
        "silence.wav",
        "silence.aac",
    ] {
        let fixture = Fixture::new(sample);
        let mut edit = request(&fixture);
        edit.updates = vec![
            field("title", "Core fields"),
            field("artist", "The Artist"),
            field("album", "The Album"),
            field("genre", "Electronic"),
            field("year", "2021"),
            field("track_number", "4"),
            field("track_total", "10"),
            field("disc_number", "1"),
            field("disc_total", "2"),
            field("composer", "The Composer"),
            field("comment", "common comment"),
            field("bpm", "120"),
            field("isrc", "GBAYE0000001"),
            field("compilation", "1"),
            field("rating", "4"),
        ];
        edit_tags(&edit).unwrap_or_else(|error| panic!("{sample}: {error}"));

        let probe = music_core::metadata::read_probe(&fixture.path)
            .unwrap_or_else(|error| panic!("{sample}: {error}"));
        assert_eq!(probe.title.as_deref(), Some("Core fields"), "{sample}");
        assert_eq!(probe.artist.as_deref(), Some("The Artist"), "{sample}");
        assert_eq!(probe.album.as_deref(), Some("The Album"), "{sample}");
        assert_eq!(probe.genre.as_deref(), Some("Electronic"), "{sample}");
        assert_eq!(probe.year, Some(2021), "{sample}");
        assert_eq!(probe.track_number, Some(4), "{sample}");
        assert_eq!(probe.track_total, Some(10), "{sample}");
        assert_eq!(probe.disc_number, Some(1), "{sample}");
        assert_eq!(probe.disc_total, Some(2), "{sample}");
        assert_eq!(probe.composer.as_deref(), Some("The Composer"), "{sample}");
        assert_eq!(probe.comment.as_deref(), Some("common comment"), "{sample}");
        assert_eq!(probe.bpm, Some(120), "{sample}");
        assert_eq!(probe.isrc.as_deref(), Some("GBAYE0000001"), "{sample}");
        assert_eq!(probe.compilation, Some(true), "{sample}");
        assert_eq!(probe.rating, Some(4), "{sample}");
    }
}

fn request_for(fixture: &Fixture) -> TagEditRequest {
    TagEditRequest {
        path: fixture.path_string(),
        expected_sha256: None,
        updates: Vec::new(),
        artwork: Vec::new(),
        create_backup: false,
        backup_dir: None,
    }
}

#[test]
fn batch_preview_apply_and_history_undo_are_real() {
    let first = Fixture::new("silence.mp3");
    let second = Fixture::new("silence.mp3");
    let tmp = tempfile::tempdir().expect("temp");
    let backup_dir = tmp.path().join("backups");
    let db_path = tmp.path().join("library.sqlite3");

    let updates = vec![field("title", "Batch Title"), field("genre", "Electronic")];
    let preview = batch_edit(&BatchEditRequest {
        paths: vec![first.path_string(), second.path_string()],
        updates: updates.clone(),
        artwork: Vec::new(),
        create_backup: false,
        backup_dir: None,
        dry_run: true,
    });
    assert_eq!(preview.succeeded, 2);
    assert_eq!(preview.failed, 0);
    assert!(preview
        .items
        .iter()
        .flat_map(|item| item.diffs.iter())
        .any(|diff| diff.field == "title" && diff.after == "Batch Title"));
    let untouched = music_core::metadata::read_probe(&first.path).unwrap();
    assert_ne!(untouched.title.as_deref(), Some("Batch Title"));

    let applied = batch_edit(&BatchEditRequest {
        paths: vec![first.path_string(), second.path_string()],
        updates,
        artwork: Vec::new(),
        create_backup: true,
        backup_dir: Some(backup_dir.to_string_lossy().to_string()),
        dry_run: false,
    });
    assert_eq!(applied.succeeded, 2);
    assert_eq!(applied.failed, 0);
    let item = &applied.items[0];
    assert_eq!(
        music_core::metadata::read_probe(Path::new(&item.path))
            .unwrap()
            .title
            .as_deref(),
        Some("Batch Title")
    );

    let history_id = record_edit(
        &db_path,
        &item.path,
        item.transaction_id.as_deref().unwrap(),
        item.sha256.as_deref().unwrap(),
        r#"[{"field":"title","before":"","after":"Batch Title"}]"#,
        item.backup_path.as_deref(),
    )
    .expect("record history");
    let rows = list_history(&db_path, Some(&item.path), 10).expect("list history");
    assert_eq!(rows.len(), 1);
    assert_eq!(rows[0].id, history_id);
    assert_eq!(rows[0].status, "applied");

    let undone = undo_edit(&db_path, history_id).expect("undo");
    assert_eq!(undone.path, item.path);
    let restored = music_core::metadata::read_probe(Path::new(&item.path)).unwrap();
    assert_eq!(restored.title.as_deref(), untouched.title.as_deref());
    let rows = list_history(&db_path, Some(&item.path), 10).unwrap();
    assert_eq!(rows[0].status, "undone");
}
