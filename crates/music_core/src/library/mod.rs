//! Local music library: SQLite index, incremental scanning and browse queries.

pub mod db;
pub mod history;
pub mod query;
pub mod rename;
pub mod scan;

pub use history::{list_history, record_edit, undo_edit, EditHistoryRow, HistoryUndoResult};
pub use rename::{
    apply as apply_renames, list_history as rename_history, plan as plan_renames, render_template,
    undo as undo_rename, TemplateFields,
};

pub use query::{
    album_tracks, albums, artists, cache_clear, cache_get, cache_put, folders, genres,
    remove_folder, set_favorite, song, songs, stats, AlbumRow, ArtistRow, FolderRow, GenreRow,
    LibraryStats, SongPage, SongRow,
};
pub use scan::{import_files, scan_folder, LibraryScanReport};
