//! Verified tag and artwork writing.
//!
//! The original file is never edited in place. Every write goes through:
//!
//! 1. snapshot + optimistic-concurrency check (`expected_sha256`),
//! 2. an isolated same-format copy,
//! 3. Lofty mutation + save on the copy,
//! 4. a full re-read and field/artwork verification of the copy,
//! 5. the transactional replacement pipeline, including a rollback copy,
//! 6. a final re-read of the installed file.
//!
//! Phase 2 enables writing for MP3, FLAC and M4A. Other formats remain read-only
//! until their write path has the same test coverage.

use std::fs;
use std::path::{Path, PathBuf};

use lofty::config::WriteOptions;
use lofty::file::{AudioFile, TaggedFileExt};
use lofty::picture::{MimeType, Picture, PictureType};
use lofty::probe::Probe;
use lofty::tag::items::popularimeter::{Popularimeter, StarRating};
use lofty::tag::items::Timestamp;
use lofty::tag::{Accessor, ItemKey, ItemValue, Tag, TagItem, TagType};

use crate::api::{ArtworkEdit, AudioProbe, TagDiff, TagEditRequest, TagEditResult, TagFieldValue};
use crate::error::{CoreError, CoreResult};
use crate::formats::AudioFormat;
use crate::metadata::read_probe;
use crate::transaction;

const WRITE_FORMATS: [AudioFormat; 7] = [
    AudioFormat::Mp3,
    AudioFormat::Flac,
    AudioFormat::M4a,
    AudioFormat::Ogg,
    AudioFormat::Opus,
    AudioFormat::Wav,
    AudioFormat::Aac,
];

const TEXT_FIELDS: [&str; 11] = [
    "title",
    "artist",
    "album",
    "album_artist",
    "genre",
    "composer",
    "conductor",
    "publisher",
    "copyright",
    "encoder",
    "grouping",
];

const MULTI_VALUE_FIELDS: [&str; 5] = ["artist", "album_artist", "genre", "composer", "comment"];

/// Build, verify and atomically install an edited copy of an audio file.
pub fn edit_tags(request: &TagEditRequest) -> CoreResult<TagEditResult> {
    let path = Path::new(&request.path);
    validate_request(request)?;

    let format = crate::formats::format_from_path(path).ok_or_else(|| {
        CoreError::UnsupportedFormat(format!(
            "{} does not have a supported audio extension",
            path.display()
        ))
    })?;

    if !WRITE_FORMATS.contains(&format) {
        return Err(CoreError::UnsupportedFormat(format!(
            "writing {} tags is not enabled yet; Phase 2 enables MP3, FLAC and M4A",
            format.label()
        )));
    }

    let expected = transaction::file_snapshot(path)?;
    if let Some(expected_sha) = request
        .expected_sha256
        .as_deref()
        .map(str::trim)
        .filter(|value| !value.is_empty())
    {
        if !expected_sha.eq_ignore_ascii_case(&expected.sha256) {
            return Err(CoreError::Conflict(
                "the file changed since it was opened; reload it before saving".to_string(),
            ));
        }
    }

    let before = read_probe(path)?;
    let original_pictures = read_pictures(path)?;
    let expected_artwork = expected_pictures(&original_pictures, request)?;
    let mut warnings = Vec::new();

    let directory = tempfile::Builder::new().prefix("musictag-edit").tempdir()?;
    let candidate = candidate_path(directory.path(), path);
    fs::copy(path, &candidate)?;

    apply_to_candidate(&candidate, request, &mut warnings)?;
    verify_candidate(&candidate, request, &expected_artwork)?;

    let bytes = fs::read(&candidate)?;
    let backup_dir = request
        .create_backup
        .then(|| request.backup_dir.as_deref().map(Path::new))
        .flatten();
    if request.create_backup && backup_dir.is_none() {
        return Err(CoreError::InvalidArgument(
            "create_backup requires a backup_dir".to_string(),
        ));
    }

    let report = transaction::replace_bytes_checked(path, &bytes, backup_dir, &expected)?;

    // Read the installed file one more time. A failure here is reported, but the
    // rollback backup from the transaction still exists.
    let after = verify_installed_file(path, request, &expected_artwork)?;
    let diffs = build_diffs(&before, &after, request);

    Ok(TagEditResult {
        path: path.to_string_lossy().to_string(),
        transaction_id: report.transaction_id,
        bytes_written: report.bytes_written,
        sha256: report.sha256,
        backup_path: report.backup_path,
        verified: report.verified,
        diffs,
        artwork_changed: !request.artwork.is_empty(),
        warnings,
    })
}

/// Read the raw bytes of one embedded picture.
pub fn read_artwork(path: &Path, index: u32) -> CoreResult<Vec<u8>> {
    let tagged = Probe::open(path)
        .map_err(|error| CoreError::Parse(error.to_string()))?
        .guess_file_type()
        .map_err(|error| CoreError::Parse(error.to_string()))?
        .read()
        .map_err(|error| CoreError::Parse(error.to_string()))?;

    let tag = tagged
        .primary_tag()
        .or_else(|| tagged.first_tag())
        .ok_or_else(|| CoreError::InvalidArgument("file has no tag".to_string()))?;

    let picture = tag.pictures().get(index as usize).ok_or_else(|| {
        CoreError::InvalidArgument(format!(
            "artwork index {index} is out of range ({} pictures)",
            tag.pictures().len()
        ))
    })?;

    Ok(picture.data().to_vec())
}

/// Compute the field-level diff a write would produce, without touching the file.
/// Used by the batch preview and by the editor's "show changes" step.
pub fn preview_updates(path: &Path, updates: &[TagFieldValue]) -> CoreResult<Vec<TagDiff>> {
    let probe = read_probe(path)?;
    let mut diffs = Vec::new();

    for update in updates {
        let field = normalize_field(&update.field);
        if !is_supported_field(&field) {
            return Err(CoreError::InvalidArgument(format!(
                "field `{field}` is not writable; supported fields: {}",
                supported_fields().join(", ")
            )));
        }
        let before = probe_field(&probe, &field).unwrap_or_default();
        let after =
            expected_probe_value(&field, &cleaned_values(&update.values))?.unwrap_or_default();
        if before != after {
            diffs.push(TagDiff {
                field,
                before,
                after,
            });
        }
    }

    Ok(diffs)
}

fn validate_request(request: &TagEditRequest) -> CoreResult<()> {
    if request.updates.is_empty() && request.artwork.is_empty() {
        return Err(CoreError::InvalidArgument(
            "no tag or artwork changes were requested".to_string(),
        ));
    }

    for update in &request.updates {
        let field = normalize_field(&update.field);
        if !is_supported_field(&field) {
            return Err(CoreError::InvalidArgument(format!(
                "unsupported tag field '{}'; supported fields: {}",
                update.field,
                supported_fields().join(", ")
            )));
        }

        if update.values.len() > 1 && !MULTI_VALUE_FIELDS.contains(&field.as_str()) {
            return Err(CoreError::InvalidArgument(format!(
                "field '{}' does not support multiple values in this release",
                field
            )));
        }
    }

    for artwork in &request.artwork {
        let op = artwork.op.trim().to_ascii_lowercase();
        if !matches!(
            op.as_str(),
            "add" | "remove" | "replace" | "clear" | "set_front"
        ) {
            return Err(CoreError::InvalidArgument(format!(
                "unsupported artwork operation '{}'",
                artwork.op
            )));
        }
        if op == "add" || op == "replace" || op == "set_front" {
            if artwork.data.is_empty() {
                return Err(CoreError::InvalidArgument(
                    "artwork data is empty".to_string(),
                ));
            }
            detect_mime(&artwork.mime_type, &artwork.data)?;
            parse_picture_type(&artwork.picture_type)?;
        }
    }

    Ok(())
}

fn candidate_path(directory: &Path, original: &Path) -> PathBuf {
    let extension = original
        .extension()
        .map(|extension| extension.to_string_lossy().to_string())
        .unwrap_or_else(|| "tmp".to_string());
    directory.join(format!("candidate.{extension}"))
}

fn apply_to_candidate(
    candidate: &Path,
    request: &TagEditRequest,
    warnings: &mut Vec<String>,
) -> CoreResult<()> {
    let mut tagged = Probe::open(candidate)
        .map_err(|error| CoreError::Parse(error.to_string()))?
        .guess_file_type()
        .map_err(|error| CoreError::Parse(error.to_string()))?
        .read()
        .map_err(|error| CoreError::Parse(error.to_string()))?;

    let format = AudioFormat::from_file_type(tagged.file_type())
        .ok_or_else(|| CoreError::UnsupportedFormat("unknown container".to_string()))?;
    let default_tag_type = default_tag_type(format);

    let needs_new_tag = match tagged.primary_tag() {
        None => true,
        Some(tag) => tag.tag_type() == TagType::Id3v1 && default_tag_type == TagType::Id3v2,
    };
    if needs_new_tag {
        tagged.insert_tag(Tag::new(default_tag_type));
    }

    let tag = tagged
        .primary_tag_mut()
        .ok_or_else(|| CoreError::Verification("could not create a writable tag".to_string()))?;

    for update in &request.updates {
        apply_field(tag, update, warnings)?;
    }

    apply_artwork(tag, &request.artwork)?;

    // Keep an existing ID3v2.3 tag at v2.3 instead of silently upgrading it to
    // v2.4, which can break older car/player software.
    let mut options = WriteOptions::default();
    if format == AudioFormat::Mp3 && has_id3v23_header(candidate) {
        options = options.use_id3v23(true);
    }

    tagged
        .save_to_path(candidate, options)
        .map_err(|error| CoreError::Parse(format!("tag save failed: {error}")))?;

    Ok(())
}

/// Inspect the first bytes of an MP3 and report whether it starts with an
/// ID3v2.3 header (`ID3` + major version 3).
fn has_id3v23_header(path: &Path) -> bool {
    let mut header = [0_u8; 5];
    fs::File::open(path)
        .and_then(|mut file| std::io::Read::read_exact(&mut file, &mut header))
        .is_ok()
        && &header[..3] == b"ID3"
        && header[3] == 3
}

fn apply_field(
    tag: &mut Tag,
    update: &TagFieldValue,
    warnings: &mut Vec<String>,
) -> CoreResult<()> {
    let field = normalize_field(&update.field);
    let values = cleaned_values(&update.values);

    match field.as_str() {
        "title" => set_text(tag, ItemKey::TrackTitle, &values),
        "artist" => set_text(tag, ItemKey::TrackArtist, &values),
        "album" => set_text(tag, ItemKey::AlbumTitle, &values),
        "album_artist" => set_text(tag, ItemKey::AlbumArtist, &values),
        "genre" => set_text(tag, ItemKey::Genre, &values),
        "composer" => set_text(tag, ItemKey::Composer, &values),
        "conductor" => set_text(tag, ItemKey::Conductor, &values),
        "publisher" => set_text(tag, ItemKey::Publisher, &values),
        "copyright" => set_text(tag, ItemKey::CopyrightMessage, &values),
        "encoder" => set_text(tag, ItemKey::EncodedBy, &values),
        "grouping" => set_text(tag, ItemKey::ContentGroup, &values),
        "isrc" => set_text(tag, ItemKey::Isrc, &values),
        "comment" => set_text(tag, ItemKey::Comment, &values),
        "lyrics" => {
            let key = if tag.tag_type() == TagType::Id3v2 {
                ItemKey::UnsyncLyrics
            } else {
                ItemKey::Lyrics
            };
            set_text(tag, key, &values)
        }
        "bpm" => {
            if values.is_empty() {
                tag.remove_key(ItemKey::IntegerBpm);
                tag.remove_key(ItemKey::Bpm);
                return Ok(());
            }
            let value = parse_u32(&values[0], "bpm")?;
            tag.remove_key(ItemKey::Bpm);
            tag.remove_key(ItemKey::IntegerBpm);
            // ID3v2/MP4 use a dedicated integer frame; Vorbis Comments carry BPM as text.
            if !tag.insert_text(ItemKey::IntegerBpm, value.to_string())
                && !tag.insert_text(ItemKey::Bpm, value.to_string())
            {
                return Err(CoreError::InvalidArgument(format!(
                    "bpm cannot be represented in {:?} tags",
                    tag.tag_type()
                )));
            }
            if values.len() > 1 {
                warnings.push("only the first bpm value was written".to_string());
            }
            Ok(())
        }
        "year" => {
            if values.is_empty() {
                tag.remove_date();
                return Ok(());
            }
            let year = parse_year(&values[0])?;
            tag.set_date(Timestamp {
                year,
                ..Timestamp::default()
            });
            if values.len() > 1 {
                warnings.push("only the first year value was written".to_string());
            }
            Ok(())
        }
        "track_number" => set_number(tag, values.first(), NumberField::Track, false),
        "track_total" => set_number(tag, values.first(), NumberField::Track, true),
        "disc_number" => set_number(tag, values.first(), NumberField::Disc, false),
        "disc_total" => set_number(tag, values.first(), NumberField::Disc, true),
        "compilation" => {
            if values.is_empty() {
                tag.remove_key(ItemKey::FlagCompilation);
                return Ok(());
            }
            let text = match values[0].trim().to_ascii_lowercase().as_str() {
                "1" | "true" | "yes" | "on" => "1",
                "0" | "false" | "no" | "off" => "0",
                other => {
                    return Err(CoreError::InvalidArgument(format!(
                        "compilation expects true/false, got '{other}'"
                    )))
                }
            };
            if !tag.insert_text(ItemKey::FlagCompilation, text.to_string()) {
                return Err(CoreError::InvalidArgument(
                    "compilation is not supported by this tag format".to_string(),
                ));
            }
            Ok(())
        }
        "rating" => {
            let Some(raw) = values.first() else {
                tag.remove_key(ItemKey::Popularimeter);
                return Ok(());
            };
            let value = raw.trim().parse::<u8>().map_err(|_| {
                CoreError::InvalidArgument(format!("rating expects 0-5 stars, got '{raw}'"))
            })?;
            tag.remove_key(ItemKey::Popularimeter);
            if value == 0 {
                return Ok(());
            }
            let stars = match value {
                1 => StarRating::One,
                2 => StarRating::Two,
                3 => StarRating::Three,
                4 => StarRating::Four,
                5 => StarRating::Five,
                _ => {
                    return Err(CoreError::InvalidArgument(format!(
                        "rating expects 0-5 stars, got '{raw}'"
                    )))
                }
            };
            let rating = Popularimeter::musicbee(stars, 0);
            if !tag.insert_text(ItemKey::Popularimeter, rating.to_string()) {
                return Err(CoreError::InvalidArgument(
                    "rating is not supported by this tag format".to_string(),
                ));
            }
            if values.len() > 1 {
                warnings.push("only the first rating value was written".to_string());
            }
            Ok(())
        }
        other => Err(CoreError::InvalidArgument(format!(
            "unsupported tag field '{other}'"
        ))),
    }
}

fn set_text(tag: &mut Tag, key: ItemKey, values: &[String]) -> CoreResult<()> {
    tag.remove_key(key);
    if values.is_empty() {
        return Ok(());
    }

    for (index, value) in values.iter().enumerate() {
        let inserted = if index == 0 {
            tag.insert_text(key, value.clone())
        } else {
            tag.push(TagItem::new(key, ItemValue::Text(value.clone())))
        };

        if !inserted {
            return Err(CoreError::InvalidArgument(format!(
                "field {key:?} cannot be represented in {:?} tags",
                tag.tag_type()
            )));
        }
    }
    Ok(())
}

enum NumberField {
    Track,
    Disc,
}

fn set_number(
    tag: &mut Tag,
    value: Option<&String>,
    field: NumberField,
    total: bool,
) -> CoreResult<()> {
    let parsed = value.map(|value| parse_u32(value, "number")).transpose()?;

    match (field, total, parsed) {
        (NumberField::Track, false, Some(value)) => tag.set_track(value),
        (NumberField::Track, false, None) => tag.remove_track(),
        (NumberField::Track, true, Some(value)) => tag.set_track_total(value),
        (NumberField::Track, true, None) => tag.remove_track_total(),
        (NumberField::Disc, false, Some(value)) => tag.set_disk(value),
        (NumberField::Disc, false, None) => tag.remove_disk(),
        (NumberField::Disc, true, Some(value)) => tag.set_disk_total(value),
        (NumberField::Disc, true, None) => tag.remove_disk_total(),
    }
    Ok(())
}

fn apply_artwork(tag: &mut Tag, edits: &[ArtworkEdit]) -> CoreResult<()> {
    for edit in edits {
        match edit.op.trim().to_ascii_lowercase().as_str() {
            "clear" => {
                while !tag.pictures().is_empty() {
                    tag.remove_picture(0);
                }
            }
            "remove" => {
                let index = edit.index as usize;
                if index >= tag.pictures().len() {
                    return Err(CoreError::InvalidArgument(format!(
                        "artwork index {} is out of range ({} pictures)",
                        edit.index,
                        tag.pictures().len()
                    )));
                }
                tag.remove_picture(index);
            }
            "add" => {
                tag.push_picture(build_picture(edit)?);
            }
            "set_front" => {
                for index in (0..tag.pictures().len()).rev() {
                    if tag.pictures()[index].pic_type() == PictureType::CoverFront {
                        tag.remove_picture(index);
                    }
                }
                let mut front = edit.clone();
                front.picture_type = "CoverFront".to_string();
                tag.push_picture(build_picture(&front)?);
            }
            "replace" => {
                let index = edit.index as usize;
                if index >= tag.pictures().len() {
                    return Err(CoreError::InvalidArgument(format!(
                        "artwork index {} is out of range ({} pictures)",
                        edit.index,
                        tag.pictures().len()
                    )));
                }
                tag.set_picture(index, build_picture(edit)?);
            }
            other => {
                return Err(CoreError::InvalidArgument(format!(
                    "unsupported artwork operation '{other}'"
                )))
            }
        }
    }
    Ok(())
}

fn build_picture(edit: &ArtworkEdit) -> CoreResult<Picture> {
    let mime = detect_mime(&edit.mime_type, &edit.data)?;
    let picture_type = parse_picture_type(&edit.picture_type)?;
    let mut builder = Picture::unchecked(edit.data.clone())
        .pic_type(picture_type)
        .mime_type(mime);

    if !edit.description.is_empty() {
        builder = builder.description(edit.description.clone());
    }

    Ok(builder.build())
}

fn verify_candidate(
    path: &Path,
    request: &TagEditRequest,
    expected_artwork: &[Picture],
) -> CoreResult<()> {
    let probe = read_probe(path)?;
    verify_text_fields(&probe, request)?;
    verify_artwork(path, expected_artwork)?;
    Ok(())
}

fn verify_installed_file(
    path: &Path,
    request: &TagEditRequest,
    expected_artwork: &[Picture],
) -> CoreResult<AudioProbe> {
    let probe = read_probe(path)?;
    verify_text_fields(&probe, request)?;
    verify_artwork(path, expected_artwork)?;
    Ok(probe)
}

fn verify_text_fields(probe: &AudioProbe, request: &TagEditRequest) -> CoreResult<()> {
    for update in &request.updates {
        let field = normalize_field(&update.field);
        let values = cleaned_values(&update.values);
        let actual = probe_field(probe, &field);
        let expected = expected_probe_value(&field, &values)?;

        match (expected, actual) {
            (None, None) => {}
            (Some(expected), Some(actual)) if expected == actual => {}
            (expected, actual) => {
                return Err(CoreError::Verification(format!(
                    "field '{field}' did not verify: expected {:?}, read back {:?}",
                    expected, actual
                )))
            }
        }
    }
    Ok(())
}

fn expected_probe_value(field: &str, values: &[String]) -> CoreResult<Option<String>> {
    if values.is_empty() {
        return Ok(None);
    }
    let first = values[0].trim();
    match field {
        "compilation" => Ok(Some(
            match first.to_ascii_lowercase().as_str() {
                "1" | "true" | "yes" | "on" => "true",
                "0" | "false" | "no" | "off" => "false",
                _ => "false",
            }
            .to_string(),
        )),
        "year" => Ok(Some(parse_year(first)?.to_string())),
        "rating" => {
            let rating = parse_rating(first)?;
            Ok(if rating == 0 {
                None
            } else {
                Some(rating.to_string())
            })
        }
        "bpm" | "track_number" | "track_total" | "disc_number" | "disc_total" => {
            Ok(Some(parse_u32(first, field)?.to_string()))
        }
        _ => Ok(Some(values.join("; "))),
    }
}

fn probe_field(probe: &AudioProbe, field: &str) -> Option<String> {
    match field {
        "title" => probe.title.clone(),
        "artist" => probe.artist.clone(),
        "album" => probe.album.clone(),
        "album_artist" => probe.album_artist.clone(),
        "genre" => probe.genre.clone(),
        "year" => probe.year.map(|value| value.to_string()),
        "track_number" => probe.track_number.map(|value| value.to_string()),
        "track_total" => probe.track_total.map(|value| value.to_string()),
        "disc_number" => probe.disc_number.map(|value| value.to_string()),
        "disc_total" => probe.disc_total.map(|value| value.to_string()),
        "composer" => probe.composer.clone(),
        "conductor" => probe.conductor.clone(),
        "publisher" => probe.publisher.clone(),
        "copyright" => probe.copyright.clone(),
        "comment" => probe.comment.clone(),
        "lyrics" => probe.lyrics.clone(),
        "bpm" => probe.bpm.map(|value| value.to_string()),
        "isrc" => probe.isrc.clone(),
        "compilation" => probe
            .compilation
            .map(|value| if value { "true" } else { "false" }.to_string()),
        "rating" => probe
            .rating
            .filter(|value| *value > 0)
            .map(|value| value.to_string()),
        "encoder" => probe.encoder.clone(),
        "grouping" => probe.grouping.clone(),
        _ => None,
    }
}

fn read_pictures(path: &Path) -> CoreResult<Vec<Picture>> {
    let tagged = Probe::open(path)
        .map_err(|error| CoreError::Parse(error.to_string()))?
        .guess_file_type()
        .map_err(|error| CoreError::Parse(error.to_string()))?
        .read()
        .map_err(|error| CoreError::Parse(error.to_string()))?;
    Ok(tagged
        .primary_tag()
        .map(|tag| tag.pictures().to_vec())
        .unwrap_or_default())
}

fn expected_pictures(original: &[Picture], request: &TagEditRequest) -> CoreResult<Vec<Picture>> {
    let mut expected = original.to_vec();
    for edit in &request.artwork {
        match edit.op.trim().to_ascii_lowercase().as_str() {
            "clear" => expected.clear(),
            "remove" => {
                let index = edit.index as usize;
                if index >= expected.len() {
                    return Err(CoreError::InvalidArgument(format!(
                        "artwork index {} is out of range ({} pictures)",
                        edit.index,
                        expected.len()
                    )));
                }
                expected.remove(index);
            }
            "add" => expected.push(build_picture(edit)?),
            "set_front" => {
                expected.retain(|picture| picture.pic_type() != PictureType::CoverFront);
                let mut front = edit.clone();
                front.picture_type = "CoverFront".to_string();
                expected.push(build_picture(&front)?);
            }
            "replace" => {
                let index = edit.index as usize;
                if index >= expected.len() {
                    return Err(CoreError::InvalidArgument(format!(
                        "artwork index {} is out of range ({} pictures)",
                        edit.index,
                        expected.len()
                    )));
                }
                expected[index] = build_picture(edit)?;
            }
            other => {
                return Err(CoreError::InvalidArgument(format!(
                    "unsupported artwork operation '{other}'"
                )))
            }
        }
    }
    Ok(expected)
}

fn verify_artwork(path: &Path, expected: &[Picture]) -> CoreResult<()> {
    let tagged = Probe::open(path)
        .map_err(|error| CoreError::Parse(error.to_string()))?
        .guess_file_type()
        .map_err(|error| CoreError::Parse(error.to_string()))?
        .read()
        .map_err(|error| CoreError::Parse(error.to_string()))?;
    let tag = tagged
        .primary_tag()
        .ok_or_else(|| CoreError::Verification("no tag after saving".to_string()))?;

    let actual = tag.pictures();
    if actual.len() != expected.len() {
        return Err(CoreError::Verification(format!(
            "artwork count did not verify: expected {}, read back {}",
            expected.len(),
            actual.len()
        )));
    }

    // MP4 `covr` has no per-picture type/description fields, so Lofty reports
    // such pictures as `Other` with an empty description after a round-trip.
    // Compare strictly where the container can represent the metadata.
    let strict_picture_type = crate::formats::format_from_path(path) != Some(AudioFormat::M4a);

    for (index, (left, right)) in expected.iter().zip(actual.iter()).enumerate() {
        let same = (!strict_picture_type || left.pic_type() == right.pic_type())
            && left.mime_type().map(MimeType::as_str) == right.mime_type().map(MimeType::as_str)
            && left.data() == right.data();
        if !same {
            return Err(CoreError::Verification(format!(
                "artwork {index} did not verify (type/mime/bytes changed)"
            )));
        }
    }

    Ok(())
}

fn build_diffs(before: &AudioProbe, after: &AudioProbe, request: &TagEditRequest) -> Vec<TagDiff> {
    request
        .updates
        .iter()
        .filter_map(|update| {
            let field = normalize_field(&update.field);
            let old = probe_field(before, &field).unwrap_or_default();
            let new = probe_field(after, &field).unwrap_or_default();
            (old != new).then_some(TagDiff {
                field,
                before: old,
                after: new,
            })
        })
        .collect()
}

fn cleaned_values(values: &[String]) -> Vec<String> {
    values
        .iter()
        .map(|value| value.trim().to_string())
        .filter(|value| !value.is_empty())
        .collect()
}

fn normalize_field(field: &str) -> String {
    field.trim().to_ascii_lowercase().replace([' ', '-'], "_")
}

fn is_supported_field(field: &str) -> bool {
    TEXT_FIELDS.contains(&field)
        || matches!(
            field,
            "year"
                | "track_number"
                | "track_total"
                | "disc_number"
                | "disc_total"
                | "comment"
                | "lyrics"
                | "bpm"
                | "isrc"
                | "compilation"
                | "rating"
        )
}

fn supported_fields() -> Vec<&'static str> {
    let mut fields: Vec<&'static str> = TEXT_FIELDS.to_vec();
    fields.extend([
        "year",
        "track_number",
        "track_total",
        "disc_number",
        "disc_total",
        "comment",
        "lyrics",
        "bpm",
        "isrc",
        "compilation",
        "rating",
    ]);
    fields.sort_unstable();
    fields
}

fn default_tag_type(format: AudioFormat) -> TagType {
    match format {
        AudioFormat::Mp3 | AudioFormat::Wav | AudioFormat::Aac => TagType::Id3v2,
        AudioFormat::Flac | AudioFormat::Ogg | AudioFormat::Opus => TagType::VorbisComments,
        AudioFormat::M4a => TagType::Mp4Ilst,
        AudioFormat::Ape => TagType::Ape,
    }
}

fn parse_u32(value: &str, field: &str) -> CoreResult<u32> {
    value.trim().parse::<u32>().map_err(|_| {
        CoreError::InvalidArgument(format!(
            "{field} expects a non-negative integer, got '{value}'"
        ))
    })
}

fn parse_rating(value: &str) -> CoreResult<u8> {
    let rating = value.trim().parse::<u8>().map_err(|_| {
        CoreError::InvalidArgument(format!("rating expects 0-5 stars, got '{value}'"))
    })?;
    if rating > 5 {
        return Err(CoreError::InvalidArgument(format!(
            "rating expects 0-5 stars, got '{value}'"
        )));
    }
    Ok(rating)
}

fn parse_year(value: &str) -> CoreResult<u16> {
    let year = value
        .trim()
        .get(..4)
        .and_then(|prefix| prefix.parse::<u16>().ok())
        .filter(|year| (1000..=9999).contains(year))
        .ok_or_else(|| {
            CoreError::InvalidArgument(format!("year expects a four digit year, got '{value}'"))
        })?;
    Ok(year)
}

fn detect_mime(declared: &str, data: &[u8]) -> CoreResult<MimeType> {
    let sniffed = if data.starts_with(b"\x89PNG\r\n\x1a\n") {
        Some(MimeType::Png)
    } else if data.starts_with(&[0xFF, 0xD8, 0xFF]) {
        Some(MimeType::Jpeg)
    } else {
        None
    };

    let declared = MimeType::from_str(declared.trim());
    match (sniffed, declared) {
        (Some(sniffed), MimeType::Unknown(_)) => Ok(sniffed),
        (Some(sniffed), declared) if sniffed == declared => Ok(sniffed),
        (Some(sniffed), declared) => Err(CoreError::InvalidArgument(format!(
            "declared artwork MIME {} does not match the image bytes {}",
            declared.as_str(),
            sniffed.as_str()
        ))),
        (None, MimeType::Png | MimeType::Jpeg) => Err(CoreError::InvalidArgument(
            "artwork bytes are not a valid PNG or JPEG image".to_string(),
        )),
        (None, other) => Err(CoreError::UnsupportedFormat(format!(
            "unsupported artwork type {}; use PNG or JPEG",
            other.as_str()
        ))),
    }
}

fn parse_picture_type(value: &str) -> CoreResult<PictureType> {
    let normalized = value
        .trim()
        .to_ascii_lowercase()
        .replace([' ', '-', '_'], "");
    let picture_type = match normalized.as_str() {
        "" | "coverfront" | "front" | "frontcover" => PictureType::CoverFront,
        "coverback" | "back" | "backcover" => PictureType::CoverBack,
        "leaflet" => PictureType::Leaflet,
        "media" => PictureType::Media,
        "leadartist" => PictureType::LeadArtist,
        "artist" => PictureType::Artist,
        "conductor" => PictureType::Conductor,
        "band" => PictureType::Band,
        "composer" => PictureType::Composer,
        "lyricist" => PictureType::Lyricist,
        "recordinglocation" => PictureType::RecordingLocation,
        "duringrecording" => PictureType::DuringRecording,
        "duringperformance" => PictureType::DuringPerformance,
        "illustration" => PictureType::Illustration,
        "bandlogo" => PictureType::BandLogo,
        "publisherlogo" => PictureType::PublisherLogo,
        "other" => PictureType::Other,
        other => {
            return Err(CoreError::InvalidArgument(format!(
                "unsupported picture type '{other}'"
            )))
        }
    };
    Ok(picture_type)
}
