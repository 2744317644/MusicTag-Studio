use std::fs;
use std::path::{Path, PathBuf};

use music_core::api::{ArtworkEdit, TagEditRequest, TagFieldValue};
use music_core::library;

struct Fixture {
    _dir: tempfile::TempDir,
    music: PathBuf,
    db: PathBuf,
    artwork: PathBuf,
}

impl Fixture {
    fn new() -> Self {
        let dir = tempfile::tempdir().unwrap();
        let music = dir.path().join("music");
        fs::create_dir_all(&music).unwrap();
        for name in ["silence.mp3", "silence.flac", "silence.m4a"] {
            let source = Path::new(env!("CARGO_MANIFEST_DIR"))
                .join("../../test_assets/samples")
                .join(name);
            fs::copy(&source, music.join(name)).unwrap();
        }
        let db = dir.path().join("library.sqlite3");
        let artwork = dir.path().join("artwork");
        Self {
            _dir: dir,
            music,
            db,
            artwork,
        }
    }

    fn scan(&self, force: bool) -> library::LibraryScanReport {
        library::scan_folder(&self.db, &self.music, &self.artwork, force).unwrap()
    }
}

fn field(name: &str, values: &[&str]) -> TagFieldValue {
    TagFieldValue {
        field: name.to_string(),
        values: values.iter().map(|value| value.to_string()).collect(),
    }
}

#[test]
fn folder_prefix_limits_songs_and_accepts_a_trailing_separator() {
    let fixture = Fixture::new();
    fixture.scan(false);
    let root = fixture.music.canonicalize().unwrap();
    let root_text = root.to_string_lossy();

    let page = library::songs(&fixture.db, None, "title", false, Some(&root_text), 50, 0).unwrap();
    assert_eq!(page.total, 3);

    let with_separator = format!("{}{}", root_text, std::path::MAIN_SEPARATOR);
    let page = library::songs(
        &fixture.db,
        None,
        "title",
        false,
        Some(&with_separator),
        50,
        0,
    )
    .unwrap();
    assert_eq!(page.total, 3);

    let unrelated = fixture
        .music
        .parent()
        .unwrap()
        .join("somewhere-else")
        .to_string_lossy()
        .to_string();
    let page = library::songs(&fixture.db, None, "title", false, Some(&unrelated), 50, 0).unwrap();
    assert_eq!(page.total, 0);
}

#[test]
fn scans_real_audio_and_skips_unchanged_files() {
    let fixture = Fixture::new();
    let report = fixture.scan(false);
    assert_eq!(report.scanned, 3);
    assert_eq!(report.added, 3);
    assert_eq!(report.failed, 0);

    let stats = library::stats(&fixture.db).unwrap();
    assert_eq!(stats.track_count, 3);

    let page = library::songs(&fixture.db, None, "title", false, None, 50, 0).unwrap();
    assert_eq!(page.total, 3);
    assert_eq!(page.items.len(), 3);
    assert!(page.items.iter().any(|song| song.format_id == "flac"));

    let second = fixture.scan(false);
    assert_eq!(second.added, 0);
    assert_eq!(second.skipped, 3);

    let forced = fixture.scan(true);
    assert_eq!(forced.updated, 3);
    assert_eq!(library::stats(&fixture.db).unwrap().track_count, 3);
}

#[test]
fn tags_feed_albums_artists_search_and_favorites() {
    let fixture = Fixture::new();
    let mp3 = fixture.music.join("silence.mp3");
    let request = TagEditRequest {
        path: mp3.to_string_lossy().to_string(),
        expected_sha256: None,
        updates: vec![
            field("title", &["Moonlit Garden"]),
            field("artist", &["林间乐队", "Guest"]),
            field("album", &["Night Walk"]),
            field("album_artist", &["林间乐队"]),
            field("genre", &["Ambient"]),
            field("year", &["2024"]),
            field("track_number", &["3"]),
        ],
        artwork: vec![],
        create_backup: false,
        backup_dir: None,
    };
    music_core::metadata::write::edit_tags(&request).unwrap();
    fixture.scan(true);

    let stats = library::stats(&fixture.db).unwrap();
    assert_eq!(stats.album_count, 1);
    assert_eq!(stats.genre_count, 1);
    assert!(stats.artist_count >= 2);

    let albums = library::albums(&fixture.db).unwrap();
    assert_eq!(albums.len(), 1);
    assert_eq!(albums[0].title, "Night Walk");
    assert_eq!(albums[0].album_artist, "林间乐队");
    assert_eq!(albums[0].track_count, 1);

    let artists = library::artists(&fixture.db).unwrap();
    assert!(artists
        .iter()
        .any(|artist| artist.name == "林间乐队" && artist.track_count == 1));

    let found = library::songs(&fixture.db, Some("Moonlit"), "added", false, None, 20, 0).unwrap();
    assert_eq!(found.total, 1);
    assert_eq!(found.items[0].artist.as_deref(), Some("林间乐队; Guest"));

    let song_id = found.items[0].id;
    assert!(library::set_favorite(&fixture.db, song_id, true).unwrap());
    let favorites = library::songs(&fixture.db, None, "title", true, None, 20, 0).unwrap();
    assert_eq!(favorites.total, 1);
    assert!(favorites.items[0].is_favorite);

    assert!(!library::set_favorite(&fixture.db, song_id, false).unwrap());
    assert_eq!(library::stats(&fixture.db).unwrap().favorite_count, 0);
}

#[test]
fn caches_embedded_artwork_and_prunes_removed_files() {
    let fixture = Fixture::new();
    let mp3 = fixture.music.join("silence.mp3");
    let cover =
        fs::read(Path::new(env!("CARGO_MANIFEST_DIR")).join("../../test_assets/samples/cover.png"))
            .unwrap();
    let request = TagEditRequest {
        path: mp3.to_string_lossy().to_string(),
        expected_sha256: None,
        updates: vec![
            field("title", &["Artwork Test"]),
            field("album", &["Cover Album"]),
            field("album_artist", &["Cover Artist"]),
        ],
        artwork: vec![ArtworkEdit {
            op: "add".to_string(),
            index: 0,
            picture_type: "CoverFront".to_string(),
            mime_type: "image/png".to_string(),
            description: "Front".to_string(),
            data: cover,
        }],
        create_backup: false,
        backup_dir: None,
    };
    music_core::metadata::write::edit_tags(&request).unwrap();
    fixture.scan(true);

    let page = library::songs(&fixture.db, None, "title", false, None, 10, 0).unwrap();
    let song = page
        .items
        .iter()
        .find(|song| song.format_id == "mp3")
        .unwrap();
    let cache_path = song.artwork_path.as_deref().expect("cached cover path");
    assert!(Path::new(cache_path).is_file());

    let albums = library::albums(&fixture.db).unwrap();
    assert_eq!(albums[0].cover_path.as_deref(), Some(cache_path));

    fs::remove_file(fixture.music.join("silence.flac")).unwrap();
    let report = fixture.scan(false);
    assert_eq!(report.removed, 1);
    assert_eq!(library::stats(&fixture.db).unwrap().track_count, 2);

    let folders = library::folders(&fixture.db).unwrap();
    assert_eq!(folders.len(), 1);
    assert!(library::remove_folder(&fixture.db, folders[0].id).unwrap());
    assert_eq!(library::stats(&fixture.db).unwrap().track_count, 0);
}

#[test]
fn online_cache_roundtrip_and_clear() {
    let fixture = Fixture::new();
    fixture.scan(false);
    library::cache_put(&fixture.db, "mb:search:test", "{\"ok\":true}", 3600).unwrap();
    assert_eq!(
        library::cache_get(&fixture.db, "mb:search:test").unwrap(),
        Some("{\"ok\":true}".to_string())
    );
    library::cache_put(&fixture.db, "mb:expired", "old", 0).unwrap();
    assert_eq!(
        library::cache_get(&fixture.db, "mb:expired").unwrap(),
        Some("old".to_string())
    );
    assert_eq!(library::cache_clear(&fixture.db, "mb:search").unwrap(), 1);
    assert!(library::cache_get(&fixture.db, "mb:search:test")
        .unwrap()
        .is_none());
    assert_eq!(
        library::cache_get(&fixture.db, "mb:expired").unwrap(),
        Some("old".to_string())
    );
}
