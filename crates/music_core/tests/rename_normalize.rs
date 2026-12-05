//! Real-file tests for Phase 6 rename and normalization.

use std::fs;
use std::path::{Path, PathBuf};

use music_core::api::{
    ArtworkEdit, NormalizeOptions, NormalizeRequest, TagEditRequest, TagFieldValue,
};
use music_core::library::{
    apply_renames, import_files, plan_renames, rename_history, songs, undo_rename,
};
use music_core::metadata::normalize::normalize_batch;
use music_core::metadata::read_probe;
use music_core::metadata::write::edit_tags;
use tempfile::TempDir;

fn samples_dir() -> PathBuf {
    Path::new(env!("CARGO_MANIFEST_DIR"))
        .join("../../test_assets/samples")
        .canonicalize()
        .expect("test_assets/samples must exist")
}

struct Fixture {
    dir: TempDir,
    path: PathBuf,
    db: PathBuf,
    artwork: PathBuf,
    root: PathBuf,
}

impl Fixture {
    fn new(name: &str) -> Self {
        let dir = tempfile::tempdir().expect("temp dir");
        let path = dir.path().join(name);
        fs::copy(samples_dir().join(name), &path).expect("copy sample");
        let db = dir.path().join("library.sqlite3");
        let artwork = dir.path().join("artwork");
        let root = dir.path().join("renamed");
        fs::create_dir_all(&root).expect("rename root");
        Self {
            dir,
            path,
            db,
            artwork,
            root,
        }
    }

    fn path_string(&self) -> String {
        self.path.to_string_lossy().to_string()
    }

    fn db_string(&self) -> String {
        self.db.to_string_lossy().to_string()
    }

    fn song_id(&self) -> i32 {
        import_files(&self.db, &[self.path.clone()], &self.artwork).expect("import");
        self.id_for(&self.path)
    }

    fn id_for(&self, path: &Path) -> i32 {
        songs(&self.db, None, "title", false, None, 50, 0)
            .expect("songs")
            .items
            .into_iter()
            .find(|song| {
                Path::new(&song.path)
                    .canonicalize()
                    .ok()
                    .zip(path.canonicalize().ok())
                    .is_some_and(|(left, right)| left == right)
            })
            .expect("indexed song")
            .id
    }

    fn set_tags(&self, fields: &[(&str, &str)]) {
        let updates = fields
            .iter()
            .map(|(field, value)| TagFieldValue {
                field: (*field).to_string(),
                values: vec![(*value).to_string()],
            })
            .collect();
        edit_tags(&TagEditRequest {
            path: self.path_string(),
            expected_sha256: None,
            updates,
            artwork: Vec::new(),
            create_backup: false,
            backup_dir: None,
        })
        .expect("write tags");
    }
}

#[test]
fn rename_plan_apply_and_undo_move_the_file_and_database_row() {
    let fixture = Fixture::new("silence.mp3");
    let id = fixture.song_id();
    fixture.set_tags(&[
        ("title", "Moonlit Garden"),
        ("artist", "Lin Yue"),
        ("album", "Night"),
        ("track_number", "3"),
    ]);

    let template = "%artist%/%album%/%track2% - %title%";
    let root = fixture.root.to_string_lossy().to_string();
    let planned = plan_renames(&fixture.db, &[id], template, Some(&root)).expect("plan");
    assert_eq!(planned.ready, 1);
    assert_eq!(planned.items[0].status, "ready");
    let expected = fixture
        .root
        .join("Lin Yue")
        .join("Night")
        .join("03 - Moonlit Garden.mp3");
    assert_eq!(Path::new(&planned.items[0].target_path), expected);

    let report = apply_renames(&fixture.db, &[id], template, Some(&root)).expect("apply");
    assert_eq!(report.renamed, 1);
    assert!(report.items[0].success);
    assert!(!fixture.path.exists());
    assert!(expected.exists());
    let history = rename_history(&fixture.db, 10).expect("history");
    assert_eq!(history.len(), 1);
    let canonical_expected = std::fs::canonicalize(&expected).expect("canonical target");
    assert_eq!(history[0].new_path, plain_path(&canonical_expected));

    let indexed = songs(&fixture.db, None, "title", false, None, 10, 0).expect("songs");
    assert_eq!(indexed.items.len(), 1);
    assert_eq!(indexed.items[0].path, plain_path(&canonical_expected));

    let undone = undo_rename(&fixture.db, history[0].id).expect("undo");
    assert_eq!(undone.status, "undone");
    assert!(fixture.path.exists());
    assert!(!expected.exists());
    let restored = songs(&fixture.db, None, "title", false, None, 10, 0).expect("songs after undo");
    let canonical_original = std::fs::canonicalize(&fixture.path).expect("canonical source");
    assert_eq!(restored.items[0].path, plain_path(&canonical_original));
}

#[test]
fn rename_plan_reports_collisions_without_touching_files() {
    let first = Fixture::new("silence.mp3");
    let second_path = first.dir.path().join("second.mp3");
    fs::copy(&first.path, &second_path).expect("copy second mp3");
    fs::create_dir_all(&first.artwork).expect("artwork dir");
    import_files(&first.db, &[second_path.clone()], &first.artwork).expect("import second");
    let first_id = first.song_id();
    let second_id = first.id_for(&second_path);
    first.set_tags(&[("title", "Same"), ("artist", "Same"), ("album", "Same")]);
    edit_tags(&TagEditRequest {
        path: first
            .dir
            .path()
            .join("second.mp3")
            .to_string_lossy()
            .to_string(),
        expected_sha256: None,
        updates: ["title", "artist", "album"]
            .iter()
            .map(|field| TagFieldValue {
                field: (*field).to_string(),
                values: vec!["Same".to_string()],
            })
            .collect(),
        artwork: Vec::new(),
        create_backup: false,
        backup_dir: None,
    })
    .expect("write second tags");
    assert!(second_id > 0);
    let root = first.root.to_string_lossy().to_string();
    let planned = plan_renames(
        &first.db,
        &[first_id, second_id],
        "%artist%/%album%/%title%",
        Some(&root),
    )
    .expect("plan");
    // The first duplicate is still renameable; the second is a conflict.
    assert_eq!(planned.ready, 1);
    assert_eq!(planned.conflicts, 1);
    assert!(first.path.exists());
}

#[test]
fn normalization_previews_then_applies_cleaned_fields() {
    let fixture = Fixture::new("silence.flac");
    fixture.set_tags(&[
        ("title", "  Moonlit\u{200B}   Garden  "),
        ("artist", "Lin  Yue"),
        ("album", " Night "),
        ("genre", "Rock; Pop"),
    ]);

    let request = NormalizeRequest {
        paths: vec![fixture.path_string()],
        options: NormalizeOptions {
            trim: true,
            collapse_whitespace: true,
            strip_zero_width: true,
            capitalize_words: false,
        },
        dry_run: true,
        create_backup: true,
        backup_dir: Some(fixture.dir.path().to_string_lossy().to_string()),
    };
    let before = read_probe(&fixture.path).expect("probe before normalize");
    eprintln!("before title: {:?}", before.title);
    let preview = normalize_batch(&request);
    assert_eq!(preview.changed, 1);
    assert_eq!(preview.failed, 0);
    assert!(preview.items[0]
        .diffs
        .iter()
        .any(|diff| diff.field == "title" && diff.after == "Moonlit Garden"));

    let apply = normalize_batch(&NormalizeRequest {
        dry_run: false,
        ..request
    });
    assert_eq!(apply.changed, 1);
    assert!(apply.items[0].backup_path.is_some());
    let probe = read_probe(&fixture.path).expect("probe");
    assert_eq!(probe.title.as_deref(), Some("Moonlit Garden"));
    assert_eq!(probe.artist.as_deref(), Some("Lin Yue"));
    assert_eq!(probe.album.as_deref(), Some("Night"));
}

#[test]
fn set_front_replaces_an_existing_front_cover() {
    let fixture = Fixture::new("silence.flac");
    let data = fs::read(samples_dir().join("cover.jpg")).expect("cover");
    let result = edit_tags(&TagEditRequest {
        path: fixture.path_string(),
        expected_sha256: None,
        updates: Vec::new(),
        artwork: vec![ArtworkEdit {
            op: "set_front".to_string(),
            index: 0,
            picture_type: "Other".to_string(),
            mime_type: "image/jpeg".to_string(),
            description: "batch front".to_string(),
            data: data.clone(),
        }],
        create_backup: false,
        backup_dir: None,
    })
    .expect("set front");
    assert!(result.verified);
    let probe = read_probe(&fixture.path).expect("probe");
    assert_eq!(probe.artwork.len(), 1);
    assert_eq!(probe.artwork[0].mime_type, "image/jpeg");

    let second = edit_tags(&TagEditRequest {
        path: fixture.path_string(),
        expected_sha256: None,
        updates: Vec::new(),
        artwork: vec![ArtworkEdit {
            op: "set_front".to_string(),
            index: 0,
            picture_type: "CoverFront".to_string(),
            mime_type: "image/png".to_string(),
            description: "second".to_string(),
            data: fs::read(samples_dir().join("cover.png")).expect("png"),
        }],
        create_backup: false,
        backup_dir: None,
    })
    .expect("replace front");
    assert!(second.verified);
    let probe = read_probe(&fixture.path).expect("probe");
    assert_eq!(
        probe.artwork.len(),
        1,
        "set_front must not accumulate covers"
    );
    assert_eq!(probe.artwork[0].mime_type, "image/png");
}

fn plain_path(path: &Path) -> String {
    let text = path.to_string_lossy();
    text.strip_prefix(r"\\?\").unwrap_or(&text).to_string()
}
