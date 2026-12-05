//! Metadata inspection and verified writing backed by Lofty.
//!
//! The probe is format-agnostic; write support is deliberately limited to the
//! formats covered by the Phase 2 test matrix.

pub mod batch;
pub mod normalize;
pub mod write;

use std::fs;
use std::path::Path;

use lofty::file::{AudioFile, TaggedFileExt};
use lofty::probe::Probe;
use lofty::tag::{Accessor, ItemKey, ItemValue};

use crate::api::{ArtworkInfo, AudioProbe, TagPair};
use crate::error::{CoreError, CoreResult};
use crate::formats::AudioFormat;

/// Read audio properties and every readable tag item from a file.
pub fn read_probe(path: &Path) -> CoreResult<AudioProbe> {
    let file_meta = fs::metadata(path).map_err(|error| {
        if error.kind() == std::io::ErrorKind::NotFound {
            CoreError::FileNotFound(path.to_path_buf())
        } else {
            CoreError::Io(error)
        }
    })?;

    if !file_meta.is_file() {
        return Err(CoreError::NotAFile(path.to_path_buf()));
    }

    if file_meta.len() == 0 {
        return Err(CoreError::Parse("file is empty".to_string()));
    }

    // `guess_file_type` verifies the container instead of trusting the extension.
    let tagged = Probe::open(path)
        .map_err(|error| CoreError::Parse(error.to_string()))?
        .guess_file_type()
        .map_err(|error| CoreError::Parse(error.to_string()))?
        .read()
        .map_err(|error| CoreError::Parse(error.to_string()))?;

    let file_type = tagged.file_type();
    let format = AudioFormat::from_file_type(file_type).ok_or_else(|| {
        CoreError::UnsupportedFormat(format!(
            "container detected as {:?} is not in the supported catalog",
            file_type
        ))
    })?;

    let properties = tagged.properties();
    let primary_tag = tagged.primary_tag().or_else(|| tagged.first_tag());

    let mut warnings = Vec::new();
    let tag_types: Vec<String> = tagged
        .tags()
        .iter()
        .map(|tag| format!("{:?}", tag.tag_type()))
        .collect();

    if primary_tag.is_none() {
        warnings.push(
            "No tag was found. Only audio properties are available for this file.".to_string(),
        );
    } else if tag_types.len() == 1 && tag_types[0] == "Id3v1" {
        warnings.push(
            "Only a legacy ID3v1 tag was found; some fields are unavailable or truncated."
                .to_string(),
        );
    }

    let mut probe = AudioProbe {
        path: path.to_string_lossy().to_string(),
        file_name: path
            .file_name()
            .map(|name| name.to_string_lossy().to_string())
            .unwrap_or_default(),
        format_id: format.id().to_string(),
        format_label: format.label().to_string(),
        file_size: file_meta.len(),
        duration_ms: Some(properties.duration().as_millis() as u64),
        overall_bitrate_kbps: properties.overall_bitrate().map(|value| value / 1000),
        audio_bitrate_kbps: properties.audio_bitrate().map(|value| value / 1000),
        sample_rate_hz: properties.sample_rate(),
        bit_depth: properties.bit_depth(),
        channels: properties.channels(),
        tag_types,
        primary_tag_type: primary_tag.map(|tag| format!("{:?}", tag.tag_type())),
        title: None,
        artist: None,
        album: None,
        album_artist: None,
        genre: None,
        year: None,
        track_number: None,
        track_total: None,
        disc_number: None,
        disc_total: None,
        composer: None,
        conductor: None,
        publisher: None,
        copyright: None,
        comment: None,
        lyrics: None,
        bpm: None,
        isrc: None,
        compilation: None,
        rating: None,
        encoder: None,
        grouping: None,
        artwork: Vec::new(),
        extra_tags: Vec::new(),
        warnings,
    };

    if let Some(tag) = primary_tag {
        probe.title = owned(tag.title());
        probe.artist = joined(tag, ItemKey::TrackArtist);
        probe.album = owned(tag.album());
        probe.genre = joined(tag, ItemKey::Genre);
        probe.comment = joined(tag, ItemKey::Comment);
        probe.album_artist = joined(tag, ItemKey::AlbumArtist);
        probe.composer = joined(tag, ItemKey::Composer);
        probe.conductor = joined(tag, ItemKey::Conductor);
        probe.publisher = joined(tag, ItemKey::Publisher);
        probe.copyright = joined(tag, ItemKey::CopyrightMessage);
        probe.lyrics = joined(tag, ItemKey::Lyrics).or_else(|| joined(tag, ItemKey::UnsyncLyrics));
        probe.isrc = joined(tag, ItemKey::Isrc);
        probe.grouping = joined(tag, ItemKey::ContentGroup);
        probe.encoder = joined(tag, ItemKey::EncodedBy)
            .or_else(|| joined(tag, ItemKey::EncoderSoftware))
            .or_else(|| joined(tag, ItemKey::EncoderSettings));
        probe.year = tag.date().map(|date| u32::from(date.year));
        probe.track_number = tag.track();
        probe.track_total = tag.track_total();
        probe.disc_number = tag.disk();
        probe.disc_total = tag.disk_total();
        probe.bpm = joined(tag, ItemKey::Bpm)
            .or_else(|| joined(tag, ItemKey::IntegerBpm))
            .and_then(|value| value.parse::<u32>().ok());
        probe.compilation = joined(tag, ItemKey::FlagCompilation).map(|value| {
            matches!(
                value.trim().to_ascii_lowercase().as_str(),
                "1" | "true" | "yes"
            )
        });
        probe.rating = tag.ratings().next().map(|rating| rating.rating() as u8);

        probe.artwork = tag
            .pictures()
            .iter()
            .enumerate()
            .map(|(index, picture)| ArtworkInfo {
                index: index as u32,
                picture_type: format!("{:?}", picture.pic_type()),
                mime_type: picture
                    .mime_type()
                    .map(|mime| mime.to_string())
                    .unwrap_or_else(|| "application/octet-stream".to_string()),
                description: picture.description().unwrap_or_default().to_string(),
                byte_length: picture.data().len() as u64,
            })
            .collect();

        probe.extra_tags = tag
            .items()
            .map(|item| TagPair {
                key: format!("{:?}", item.key()),
                raw_key: item
                    .key()
                    .map_key(tag.tag_type())
                    .map(str::to_string)
                    .unwrap_or_else(|| format!("{:?}", item.key())),
                value: item_value_to_string(item.value()),
            })
            .collect();
    }

    Ok(probe)
}

fn owned(value: Option<std::borrow::Cow<'_, str>>) -> Option<String> {
    value.map(|value| value.to_string())
}

fn joined(tag: &lofty::tag::Tag, key: ItemKey) -> Option<String> {
    let values: Vec<&str> = tag
        .get_strings(key)
        .map(str::trim)
        .filter(|value| !value.is_empty())
        .collect();

    if values.is_empty() {
        None
    } else {
        Some(values.join("; "))
    }
}

fn item_value_to_string(value: &ItemValue) -> String {
    match value {
        ItemValue::Text(text) | ItemValue::Locator(text) => text.clone(),
        ItemValue::Binary(bytes) => format!("<binary: {} bytes>", bytes.len()),
    }
}

#[cfg(test)]
mod tests {
    use super::*;
    use std::io::Write;

    /// Build a valid 16-bit PCM mono WAV with one second of silence.
    fn write_silent_wav(path: &Path) {
        let sample_rate = 8_000u32;
        let channels = 1u16;
        let bits_per_sample = 16u16;
        let data_len = sample_rate * u32::from(channels) * u32::from(bits_per_sample) / 8;
        let mut file = fs::File::create(path).expect("create wav");
        file.write_all(b"RIFF").unwrap();
        file.write_all(&(36 + data_len).to_le_bytes()).unwrap();
        file.write_all(b"WAVEfmt ").unwrap();
        file.write_all(&16u32.to_le_bytes()).unwrap();
        file.write_all(&1u16.to_le_bytes()).unwrap();
        file.write_all(&channels.to_le_bytes()).unwrap();
        file.write_all(&sample_rate.to_le_bytes()).unwrap();
        file.write_all(&(sample_rate * u32::from(channels) * 2).to_le_bytes())
            .unwrap();
        file.write_all(&(channels * 2).to_le_bytes()).unwrap();
        file.write_all(&bits_per_sample.to_le_bytes()).unwrap();
        file.write_all(b"data").unwrap();
        file.write_all(&data_len.to_le_bytes()).unwrap();
        file.write_all(&vec![0u8; data_len as usize]).unwrap();
    }

    #[test]
    fn probes_a_real_wav_container() {
        let dir = tempfile::tempdir().unwrap();
        let path = dir.path().join("silence.wav");
        write_silent_wav(&path);

        let probe = read_probe(&path).expect("probe wav");
        assert_eq!(probe.format_id, "wav");
        assert_eq!(probe.file_size, fs::metadata(&path).unwrap().len());
        assert_eq!(probe.sample_rate_hz, Some(8_000));
        assert_eq!(probe.channels, Some(1));
        assert!(probe.duration_ms.unwrap() >= 900);
        assert!(probe.title.is_none());
    }

    #[test]
    fn reports_missing_file_as_typed_error() {
        let dir = tempfile::tempdir().unwrap();
        let error = read_probe(&dir.path().join("absent.mp3")).unwrap_err();
        assert_eq!(error.code(), "E_FILE_NOT_FOUND");
    }

    #[test]
    fn rejects_unsupported_container() {
        let dir = tempfile::tempdir().unwrap();
        let path = dir.path().join("note.txt");
        fs::write(&path, b"this is not audio at all").unwrap();
        let error = read_probe(&path).unwrap_err();
        assert!(matches!(
            error,
            CoreError::Parse(_) | CoreError::UnsupportedFormat(_)
        ));
    }
}
