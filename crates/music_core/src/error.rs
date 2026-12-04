//! Error types shared by the core engine.
//!
//! Every error carries a stable machine-readable code so the Flutter layer can
//! present actionable messages without parsing human text.

use std::path::PathBuf;

use thiserror::Error;

#[derive(Debug, Error)]
pub enum CoreError {
    #[error("file does not exist: {0}")]
    FileNotFound(PathBuf),

    #[error("path is not a regular file: {0}")]
    NotAFile(PathBuf),

    #[error("unsupported audio format: {0}")]
    UnsupportedFormat(String),

    #[error("failed to parse audio file: {0}")]
    Parse(String),

    #[error("i/o error: {0}")]
    Io(#[from] std::io::Error),

    #[error("the source file changed while the transaction was running: {0}")]
    Conflict(String),

    #[error("verification failed: {0}")]
    Verification(String),

    #[error("invalid argument: {0}")]
    InvalidArgument(String),

    #[error("library database error: {0}")]
    Database(String),
}

impl CoreError {
    /// Stable error code used by the UI and by automated tests.
    pub const fn code(&self) -> &'static str {
        match self {
            Self::FileNotFound(_) => "E_FILE_NOT_FOUND",
            Self::NotAFile(_) => "E_NOT_A_FILE",
            Self::UnsupportedFormat(_) => "E_UNSUPPORTED_FORMAT",
            Self::Parse(_) => "E_PARSE",
            Self::Io(_) => "E_IO",
            Self::Conflict(_) => "E_CONFLICT",
            Self::Verification(_) => "E_VERIFICATION",
            Self::InvalidArgument(_) => "E_INVALID_ARGUMENT",
            Self::Database(_) => "E_DATABASE",
        }
    }

    /// Stable, single-line representation crossing the FFI boundary.
    pub fn to_api_string(&self) -> String {
        format!("{}: {}", self.code(), self)
    }
}

pub type CoreResult<T> = Result<T, CoreError>;

impl From<lofty::error::FileParseError> for CoreError {
    fn from(value: lofty::error::FileParseError) -> Self {
        Self::Parse(value.to_string())
    }
}

impl From<rusqlite::Error> for CoreError {
    fn from(value: rusqlite::Error) -> Self {
        Self::Database(value.to_string())
    }
}
