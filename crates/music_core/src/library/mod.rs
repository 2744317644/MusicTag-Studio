//! Local music library: SQLite index, incremental scanning and browse queries.

pub mod db;
pub mod query;
pub mod scan;

pub use query::{
    album_tracks, albums, artists, folders, genres, remove_folder, set_favorite, songs, stats,
    AlbumRow, ArtistRow, FolderRow, GenreRow, LibraryStats, SongPage, SongRow,
};
pub use scan::{import_files, scan_folder, LibraryScanReport};
