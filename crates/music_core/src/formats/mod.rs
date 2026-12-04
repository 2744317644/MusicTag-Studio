//! Audio format catalog and lightweight extension based detection.
//!
//! Actual parsing is delegated to Lofty. This module only defines the formats
//! MusicTag Studio exposes and maps file extensions / detector results to them.

use std::path::Path;

use lofty::file::FileType;

#[derive(Debug, Clone, Copy, PartialEq, Eq, Hash)]
pub enum AudioFormat {
    Mp3,
    Flac,
    M4a,
    Ogg,
    Opus,
    Wav,
    Ape,
    Aac,
}

impl AudioFormat {
    pub const ALL: [Self; 8] = [
        Self::Mp3,
        Self::Flac,
        Self::M4a,
        Self::Ogg,
        Self::Opus,
        Self::Wav,
        Self::Ape,
        Self::Aac,
    ];

    pub const fn id(self) -> &'static str {
        match self {
            Self::Mp3 => "mp3",
            Self::Flac => "flac",
            Self::M4a => "m4a",
            Self::Ogg => "ogg",
            Self::Opus => "opus",
            Self::Wav => "wav",
            Self::Ape => "ape",
            Self::Aac => "aac",
        }
    }

    pub const fn label(self) -> &'static str {
        match self {
            Self::Mp3 => "MP3 (ID3v1 / ID3v2.3 / ID3v2.4)",
            Self::Flac => "FLAC (Vorbis Comments)",
            Self::M4a => "M4A / MP4 (iTunes metadata)",
            Self::Ogg => "OGG Vorbis (Vorbis Comments)",
            Self::Opus => "OPUS (Vorbis Comments)",
            Self::Wav => "WAV (RIFF INFO / ID3v2)",
            Self::Ape => "APE (APEv2 / ID3v2)",
            Self::Aac => "AAC (ADTS / ID3v2)",
        }
    }

    pub const fn extensions(self) -> &'static [&'static str] {
        match self {
            Self::Mp3 => &["mp3"],
            Self::Flac => &["flac"],
            Self::M4a => &["m4a", "mp4", "m4b"],
            Self::Ogg => &["ogg", "oga"],
            Self::Opus => &["opus"],
            Self::Wav => &["wav", "wave"],
            Self::Ape => &["ape"],
            Self::Aac => &["aac", "adts"],
        }
    }

    /// Map Lofty's detector result to a public format.
    pub const fn from_file_type(file_type: FileType) -> Option<Self> {
        match file_type {
            FileType::Mpeg => Some(Self::Mp3),
            FileType::Flac => Some(Self::Flac),
            FileType::Mp4 => Some(Self::M4a),
            FileType::Vorbis => Some(Self::Ogg),
            FileType::Opus => Some(Self::Opus),
            FileType::Wav => Some(Self::Wav),
            FileType::Ape => Some(Self::Ape),
            FileType::Aac => Some(Self::Aac),
            _ => None,
        }
    }
}

/// Resolve a format from a file extension, case-insensitively.
pub fn format_from_extension(extension: &str) -> Option<AudioFormat> {
    let normalized = extension.trim_start_matches('.').to_ascii_lowercase();
    AudioFormat::ALL
        .into_iter()
        .find(|format| format.extensions().contains(&normalized.as_str()))
}

/// Resolve a format from a path's extension.
pub fn format_from_path(path: &Path) -> Option<AudioFormat> {
    path.extension()
        .and_then(|extension| extension.to_str())
        .and_then(format_from_extension)
}

/// All extensions accepted by the import picker.
pub fn supported_extensions() -> Vec<&'static str> {
    let mut extensions: Vec<&'static str> = AudioFormat::ALL
        .into_iter()
        .flat_map(|format| format.extensions().iter().copied())
        .collect();
    extensions.sort_unstable();
    extensions.dedup();
    extensions
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn maps_every_supported_extension() {
        for format in AudioFormat::ALL {
            for extension in format.extensions() {
                assert_eq!(
                    format_from_extension(extension),
                    Some(format),
                    "extension {extension} should map to {:?}",
                    format
                );
            }
        }
    }

    #[test]
    fn extension_matching_is_case_insensitive_and_dot_tolerant() {
        assert_eq!(format_from_extension(".MP3"), Some(AudioFormat::Mp3));
        assert_eq!(format_from_extension("FlAc"), Some(AudioFormat::Flac));
        assert_eq!(format_from_extension("m4a"), Some(AudioFormat::M4a));
    }

    #[test]
    fn rejects_unknown_extensions() {
        assert_eq!(format_from_extension("txt"), None);
        assert_eq!(format_from_extension(""), None);
        assert_eq!(format_from_extension("mp3 "), None);
    }

    #[test]
    fn reads_extension_from_paths() {
        assert_eq!(
            format_from_path(Path::new("/music/song.FLAC")),
            Some(AudioFormat::Flac)
        );
        assert_eq!(format_from_path(Path::new("/music/README")), None);
    }

    #[test]
    fn supported_extension_list_is_sorted_and_unique() {
        let extensions = supported_extensions();
        let mut sorted = extensions.clone();
        sorted.sort_unstable();
        sorted.dedup();
        assert_eq!(extensions, sorted);
        assert!(extensions.contains(&"mp3"));
        assert!(extensions.contains(&"opus"));
    }
}
