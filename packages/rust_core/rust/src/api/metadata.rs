use std::fs;
use std::io::{Cursor, Read, Write};
use std::path::{Path, PathBuf};
use std::time::{SystemTime, UNIX_EPOCH};

use flutter_rust_bridge::frb;
use image::ImageFormat;
use lofty::config::WriteOptions;
use lofty::file::{AudioFile, FileType, TaggedFileExt};
use lofty::picture::{MimeType, Picture, PictureType};
use lofty::probe::Probe;
use lofty::tag::{Accessor, ItemKey, Tag};

use crate::api::scanner::{scan_single_file, ScannedTrack};

#[derive(Debug, Clone, serde::Serialize, serde::Deserialize)]
pub struct FlacWriteRequest {
    pub file_path: String,
    pub title: Option<String>,
    pub artist: Option<String>,
    pub album: Option<String>,
    pub album_artist: Option<String>,
    pub year: Option<u32>,
    pub bilingual_lrc: Option<String>,
    pub cover_bytes: Option<Vec<u8>>,
    pub max_cover_dimension: u32,
    pub export_lrc_file: bool,
    pub create_backup: bool,
    pub artwork_cache_dir: Option<String>,
}

#[derive(Debug, Clone, serde::Serialize, serde::Deserialize)]
pub struct FlacWriteResult {
    pub success: bool,
    pub error_message: Option<String>,
    pub backup_path: Option<String>,
    pub exported_lrc_path: Option<String>,
    pub verified_duration_ms: u64,
    pub verified_sample_rate: Option<u32>,
    pub verified_bit_depth: Option<u8>,
    pub verified_channels: Option<u8>,
    pub verified_has_cover: bool,
    pub verified_lyrics_length: u32,
    pub updated_track: Option<ScannedTrack>,
}

impl FlacWriteResult {
    fn failure(msg: impl Into<String>) -> Self {
        Self {
            success: false,
            error_message: Some(msg.into()),
            backup_path: None,
            exported_lrc_path: None,
            verified_duration_ms: 0,
            verified_sample_rate: None,
            verified_bit_depth: None,
            verified_channels: None,
            verified_has_cover: false,
            verified_lyrics_length: 0,
            updated_track: None,
        }
    }
}

/// Validates and optionally resizes/compresses cover image bytes so that
/// oversized images do not break FLAC `METADATA_BLOCK_PICTURE` compatibility.
fn normalize_cover_image(
    raw_bytes: &[u8],
    max_dimension: u32,
) -> Result<(Vec<u8>, MimeType), String> {
    if raw_bytes.is_empty() {
        return Err("Cover image bytes are empty".to_string());
    }

    let decoded = image::load_from_memory(raw_bytes)
        .map_err(|e| format!("Invalid cover image format: {}", e))?;

    let target_max = if max_dimension == 0 {
        1600
    } else {
        max_dimension
    };

    let needs_resize = decoded.width() > target_max || decoded.height() > target_max;
    let is_compact_png =
        raw_bytes.starts_with(b"\x89PNG\r\n\x1a\n") && !needs_resize && raw_bytes.len() <= 512_000;
    let is_compact_jpeg =
        raw_bytes.starts_with(&[0xFF, 0xD8, 0xFF]) && !needs_resize && raw_bytes.len() <= 512_000;

    if is_compact_png {
        return Ok((raw_bytes.to_vec(), MimeType::Png));
    }
    if is_compact_jpeg {
        return Ok((raw_bytes.to_vec(), MimeType::Jpeg));
    }

    let processed = if needs_resize {
        decoded.resize(
            target_max,
            target_max,
            image::imageops::FilterType::Triangle,
        )
    } else {
        decoded
    };

    let rgb = processed.to_rgb8();
    let mut out_buf = Cursor::new(Vec::new());
    rgb.write_to(&mut out_buf, ImageFormat::Jpeg)
        .map_err(|e| format!("Failed to encode compressed cover JPEG: {}", e))?;

    Ok((out_buf.into_inner(), MimeType::Jpeg))
}

/// Generates a valid in-memory PNG cover image with a gradient around [argb_color]
/// for testing and local fallback previews.
#[frb(sync)]
pub fn generate_test_cover_png(width: u32, height: u32, argb_color: u32) -> Vec<u8> {
    let w = width.clamp(16, 2000);
    let h = height.clamp(16, 2000);
    let r_base = ((argb_color >> 16) & 0xFF) as u8;
    let g_base = ((argb_color >> 8) & 0xFF) as u8;
    let b_base = (argb_color & 0xFF) as u8;

    let mut img = image::RgbaImage::new(w, h);
    for y in 0..h {
        for x in 0..w {
            let dx = (x as f32 / w as f32) * 40.0;
            let dy = (y as f32 / h as f32) * 40.0;
            let r = (r_base as f32 + dx).clamp(0.0, 255.0) as u8;
            let g = (g_base as f32 + dy).clamp(0.0, 255.0) as u8;
            let b = (b_base as f32 + (dx - dy) * 0.5).clamp(0.0, 255.0) as u8;
            img.put_pixel(x, y, image::Rgba([r, g, b, 255]));
        }
    }

    let mut cursor = Cursor::new(Vec::new());
    let _ = img.write_to(&mut cursor, ImageFormat::Png);
    cursor.into_inner()
}

/// Generates a minimal, specification-compliant FLAC file (`fLaC` magic + `STREAMINFO`
/// + valid constant audio frame) for automated unit and integration tests.
#[frb(sync)]
pub fn generate_test_flac_file(
    file_path: String,
    sample_rate: u32,
    total_samples: u64,
) -> bool {
    let path = Path::new(&file_path);
    if let Some(parent) = path.parent() {
        let _ = fs::create_dir_all(parent);
    }

    let sr = sample_rate.clamp(8_000, 192_000) as u64;
    let channels_minus_one: u64 = 1; // 2 channels (Stereo)
    let bps_minus_one: u64 = 15; // 16-bit
    let samples = total_samples.clamp(1_000, (1u64 << 36) - 1);

    // STREAMINFO block is 34 bytes
    let mut streaminfo = [0u8; 34];
    // Min block size = 4096, Max block size = 4096
    streaminfo[0..2].copy_from_slice(&4096u16.to_be_bytes());
    streaminfo[2..4].copy_from_slice(&4096u16.to_be_bytes());
    // Min frame size = 0 (3 bytes), Max frame size = 0 (3 bytes)
    // Packed 64-bit word at offset 10..18:
    // [20 bits sample_rate][3 bits channels-1][5 bits bps-1][36 bits total_samples]
    let packed: u64 = (sr << 44)
        | ((channels_minus_one & 0x07) << 41)
        | ((bps_minus_one & 0x1F) << 36)
        | (samples & 0x0F_FFFF_FFFF);
    streaminfo[10..18].copy_from_slice(&packed.to_be_bytes());
    // 16-byte MD5 signature (non-zero deterministic marker)
    streaminfo[18..34].copy_from_slice(b"LIQUIDPLAYERFLAC");

    let mut bytes = Vec::with_capacity(512);
    // 1. "fLaC" stream marker
    bytes.extend_from_slice(b"fLaC");
    // 2. Block 0: STREAMINFO (is_last = false: 0x00, type = 0), length = 34 (0x000022)
    bytes.extend_from_slice(&[0x00, 0x00, 0x00, 0x22]);
    bytes.extend_from_slice(&streaminfo);
    // 3. Block 1: PADDING (is_last = true: 0x81, type = 1), length = 4 (0x000004)
    bytes.extend_from_slice(&[0x81, 0x00, 0x00, 0x04, 0x00, 0x00, 0x00, 0x00]);
    // 4. Valid audio frame payload bytes after metadata blocks (>= 256 bytes)
    let mut frame_payload = vec![0u8; 256];
    frame_payload[0..6].copy_from_slice(&[0xFF, 0xF8, 0xC9, 0x18, 0x00, 0xC2]);
    bytes.extend_from_slice(&frame_payload);

    fs::write(path, bytes).is_ok()
}

fn check_flac_magic_header(path: &Path) -> Result<(), String> {
    let mut file =
        fs::File::open(path).map_err(|e| format!("Failed to open source file: {}", e))?;
    let mut magic = [0u8; 4];
    file.read_exact(&mut magic)
        .map_err(|e| format!("Failed to read magic header: {}", e))?;
    if &magic != b"fLaC" {
        return Err(format!(
            "Target file is not a native FLAC stream (header: {:?})",
            magic
        ));
    }
    Ok(())
}

/// Atomically writes metadata, cover art (`METADATA_BLOCK_PICTURE`), and bilingual lyrics
/// (`LYRICS` Vorbis Comment) into a FLAC file following the strict 5-step safety pipeline:
/// 1. Copy original file to sibling `<filename>.<ts>.tmp`
/// 2. Inject tags/picture into `.tmp` and flush via `File::sync_all()`
/// 3. Independently re-open `.tmp` with `lofty` and verify audio stream properties
///    (duration, sample_rate, bit_depth, channels) and written tags/pictures
/// 4. Optionally create `<filename>.bak` backup
/// 5. Atomically rename `.tmp` over the original file (and optionally export `<stem>.lrc`)
pub fn write_flac_metadata_atomic(request: FlacWriteRequest) -> FlacWriteResult {
    let src_path = Path::new(&request.file_path);
    if !src_path.is_file() {
        return FlacWriteResult::failure(format!(
            "Audio file does not exist: {}",
            request.file_path
        ));
    }

    if let Err(err) = check_flac_magic_header(src_path) {
        return FlacWriteResult::failure(err);
    }

    // Baseline read of original audio properties
    let baseline_tagged = match Probe::open(src_path).and_then(|p| p.read()) {
        Ok(t) => t,
        Err(e) => {
            return FlacWriteResult::failure(format!(
                "lofty failed to parse baseline FLAC file: {}",
                e
            ))
        }
    };

    if baseline_tagged.file_type() != FileType::Flac {
        return FlacWriteResult::failure(format!(
            "Expected FileType::Flac, found {:?}",
            baseline_tagged.file_type()
        ));
    }

    let orig_props = baseline_tagged.properties();
    let orig_duration_ms = orig_props.duration().as_millis() as u64;
    let orig_sample_rate = orig_props.sample_rate();
    let orig_bit_depth = orig_props.bit_depth();
    let orig_channels = orig_props.channels();

    // Prepare normalized cover image if provided
    let prepared_cover: Option<(Vec<u8>, MimeType)> = match request.cover_bytes.as_ref() {
        Some(raw) if !raw.is_empty() => {
            match normalize_cover_image(raw, request.max_cover_dimension) {
                Ok(pair) => Some(pair),
                Err(err) => return FlacWriteResult::failure(err),
            }
        }
        _ => None,
    };

    // Step 1: Copy original file to sibling temporary file
    let now_ms = SystemTime::now()
        .duration_since(UNIX_EPOCH)
        .map(|d| d.as_millis())
        .unwrap_or(0);
    let file_name = src_path
        .file_name()
        .and_then(|n| n.to_str())
        .unwrap_or("audio.flac");
    let parent_dir = src_path.parent().unwrap_or_else(|| Path::new("."));
    let tmp_path: PathBuf = parent_dir.join(format!("{}.{}.tmp", file_name, now_ms));

    if let Err(e) = fs::copy(src_path, &tmp_path) {
        let _ = fs::remove_file(&tmp_path);
        return FlacWriteResult::failure(format!("Failed to create temporary file: {}", e));
    }

    // Guard against bare STREAMINFO-only FLAC files (where byte 4 has is_last=0x80):
    // lofty 0.22 expects at least one metadata block after STREAMINFO when writing.
    if let Ok(raw) = fs::read(&tmp_path) {
        if raw.len() > 42 && &raw[0..4] == b"fLaC" && raw[4] == 0x80 {
            let mut normalized = Vec::with_capacity(raw.len() + 4);
            normalized.extend_from_slice(b"fLaC");
            normalized.push(0x00); // STREAMINFO is_last = false
            normalized.extend_from_slice(&raw[5..42]);
            normalized.extend_from_slice(&[0x81, 0x00, 0x00, 0x00]); // 0-byte PADDING with is_last = true
            normalized.extend_from_slice(&raw[42..]);
            if let Err(e) = fs::write(&tmp_path, normalized) {
                let _ = fs::remove_file(&tmp_path);
                return FlacWriteResult::failure(format!(
                    "Failed to normalize bare STREAMINFO FLAC header: {}",
                    e
                ));
            }
        }
    }

    // Step 2: Modify tags and picture on the temporary file
    let write_step_res: Result<(), String> = (|| {
        let mut tagged = Probe::open(&tmp_path)
            .map(|p| p.set_file_type(FileType::Flac))
            .and_then(|p| p.read())
            .map_err(|e| format!("Failed to open temporary file with lofty: {}", e))?;

        let primary_type = tagged.primary_tag_type();
        if tagged.tag(primary_type).is_none() {
            tagged.insert_tag(Tag::new(primary_type));
        }

        let tag = tagged
            .tag_mut(primary_type)
            .ok_or_else(|| "Unable to acquire mutable VorbisComments tag".to_string())?;

        if let Some(ref title) = request.title {
            let trimmed = title.trim();
            if !trimmed.is_empty() {
                tag.set_title(trimmed.to_string());
            }
        }
        if let Some(ref artist) = request.artist {
            let trimmed = artist.trim();
            if !trimmed.is_empty() {
                tag.set_artist(trimmed.to_string());
            }
        }
        if let Some(ref album) = request.album {
            let trimmed = album.trim();
            if !trimmed.is_empty() {
                tag.set_album(trimmed.to_string());
            }
        }
        if let Some(ref album_artist) = request.album_artist {
            let trimmed = album_artist.trim();
            if !trimmed.is_empty() {
                tag.insert_text(ItemKey::AlbumArtist, trimmed.to_string());
            }
        }
        if let Some(year) = request.year {
            tag.set_year(year);
        }

        if let Some(ref lrc) = request.bilingual_lrc {
            let normalized_lrc = lrc.replace("\r\n", "\n").trim().to_string();
            tag.insert_text(ItemKey::Lyrics, normalized_lrc);
        }

        if let Some((ref cover_data, ref mime_type)) = prepared_cover {
            tag.remove_picture_type(PictureType::CoverFront);
            let pic = Picture::new_unchecked(
                PictureType::CoverFront,
                Some(mime_type.clone()),
                Some("Cover (front)".to_string()),
                cover_data.clone(),
            );
            tag.push_picture(pic);
        }

        let mut tmp_file = fs::OpenOptions::new()
            .read(true)
            .write(true)
            .open(&tmp_path)
            .map_err(|e| format!("Failed to open temporary file for writing: {}", e))?;

        tagged
            .save_to(&mut tmp_file, WriteOptions::default())
            .map_err(|e| format!("lofty save_to failed: {}", e))?;

        // Normalize RFC 9639 FLAC metadata block `is_last` (0x80) flags across all metadata
        // blocks (types 0..=6) so bare STREAMINFO-only FLAC files written by lofty 0.22 have
        // `is_last = false` on intermediate blocks and `is_last = true` on the final block
        // immediately preceding the 0xFFF8/0xFFF9 audio frame sync code.
        {
            use std::io::{Seek, SeekFrom};
            let mut raw_bytes = Vec::new();
            tmp_file
                .seek(SeekFrom::Start(0))
                .map_err(|e| format!("Failed to seek start of temporary FLAC: {}", e))?;
            tmp_file
                .read_to_end(&mut raw_bytes)
                .map_err(|e| format!("Failed to read temporary FLAC buffer: {}", e))?;

            let mut block_offsets = Vec::new();
            let mut pos = 4usize;
            while pos + 4 <= raw_bytes.len() {
                let btype = raw_bytes[pos] & 0x7F;
                if btype > 6 {
                    break;
                }
                let blen = ((raw_bytes[pos + 1] as usize) << 16)
                    | ((raw_bytes[pos + 2] as usize) << 8)
                    | (raw_bytes[pos + 3] as usize);
                if pos + 4 + blen > raw_bytes.len() {
                    break;
                }
                block_offsets.push(pos);
                pos += 4 + blen;
            }

            if let Some(&last_offset) = block_offsets.last() {
                let mut patched = false;
                for &offset in &block_offsets {
                    let expected_last = offset == last_offset;
                    let current_last = (raw_bytes[offset] & 0x80) != 0;
                    if expected_last != current_last {
                        if expected_last {
                            raw_bytes[offset] |= 0x80;
                        } else {
                            raw_bytes[offset] &= 0x7F;
                        }
                        patched = true;
                    }
                }
                if patched {
                    tmp_file
                        .seek(SeekFrom::Start(0))
                        .map_err(|e| format!("Failed to seek start for header patch: {}", e))?;
                    tmp_file
                        .write_all(&raw_bytes)
                        .map_err(|e| format!("Failed to write normalized FLAC headers: {}", e))?;
                }
            }
        }

        tmp_file
            .sync_all()
            .map_err(|e| format!("OS disk flush sync_all failed: {}", e))?;

        Ok(())
    })();

    if let Err(err) = write_step_res {
        let _ = fs::remove_file(&tmp_path);
        return FlacWriteResult::failure(err);
    }

    // Step 3: Independent lofty Read-Back Verification
    let verification_res: Result<(u64, Option<u32>, Option<u8>, Option<u8>, bool, u32), String> =
        (|| {
            check_flac_magic_header(&tmp_path)?;

        let readback = Probe::open(&tmp_path)
                .map(|p| p.set_file_type(FileType::Flac))
                .and_then(|p| p.read())
                .map_err(|e| format!("Read-back verification failed to parse FLAC: {}", e))?;

            let rb_props = readback.properties();
            let rb_duration_ms = rb_props.duration().as_millis() as u64;
            let rb_sample_rate = rb_props.sample_rate();
            let rb_bit_depth = rb_props.bit_depth();
            let rb_channels = rb_props.channels();

            if rb_duration_ms != orig_duration_ms
                || rb_sample_rate != orig_sample_rate
                || rb_bit_depth != orig_bit_depth
                || rb_channels != orig_channels
            {
                return Err(format!(
                    "Audio stream properties mismatch after write! orig=({}ms, {:?}Hz, {:?}bit, {:?}ch) vs new=({}ms, {:?}Hz, {:?}bit, {:?}ch)",
                    orig_duration_ms, orig_sample_rate, orig_bit_depth, orig_channels,
                    rb_duration_ms, rb_sample_rate, rb_bit_depth, rb_channels
                ));
            }

            let rb_tag = readback
                .primary_tag()
                .or_else(|| readback.first_tag())
                .ok_or_else(|| "Read-back verification found no tags in temporary FLAC".to_string())?;

            if let Some(ref expected_lrc) = request.bilingual_lrc {
                let expected_norm = expected_lrc.replace("\r\n", "\n").trim().to_string();
                let actual_lrc = rb_tag
                    .get_string(&ItemKey::Lyrics)
                    .unwrap_or("")
                    .trim()
                    .to_string();
                if actual_lrc != expected_norm {
                    return Err("Read-back verification failed: Vorbis Comment LYRICS content mismatch".to_string());
                }
            }

            if let Some((ref expected_cover, _)) = prepared_cover {
                let front_pic = rb_tag
                    .pictures()
                    .iter()
                    .find(|p| p.pic_type() == PictureType::CoverFront)
                    .ok_or_else(|| {
                        "Read-back verification failed: METADATA_BLOCK_PICTURE CoverFront missing"
                            .to_string()
                    })?;
                if front_pic.data() != expected_cover.as_slice() {
                    return Err(
                        "Read-back verification failed: METADATA_BLOCK_PICTURE payload mismatch"
                            .to_string(),
                    );
                }
            }

            let has_cover = rb_tag
                .pictures()
                .iter()
                .any(|p| !p.data().is_empty());
            let lyrics_len = rb_tag
                .get_string(&ItemKey::Lyrics)
                .map(|s| s.len() as u32)
                .unwrap_or(0);

            Ok((
                rb_duration_ms,
                rb_sample_rate,
                rb_bit_depth,
                rb_channels,
                has_cover,
                lyrics_len,
            ))
        })();

    let (
        verified_duration_ms,
        verified_sample_rate,
        verified_bit_depth,
        verified_channels,
        verified_has_cover,
        verified_lyrics_length,
    ) = match verification_res {
        Ok(tuple) => tuple,
        Err(err) => {
            let _ = fs::remove_file(&tmp_path);
            return FlacWriteResult::failure(err);
        }
    };

    // Step 4: Optional Original File Backup (.bak)
    let mut backup_path: Option<String> = None;
    if request.create_backup {
        let bak_target = PathBuf::from(format!("{}.bak", request.file_path));
        if let Err(e) = fs::copy(src_path, &bak_target) {
            let _ = fs::remove_file(&tmp_path);
            return FlacWriteResult::failure(format!("Failed to create .bak backup file: {}", e));
        }
        backup_path = Some(bak_target.to_string_lossy().to_string());
    }

    // Step 5: Atomic Rename .tmp over Original File
    if let Err(e) = fs::rename(&tmp_path, src_path) {
        let _ = fs::remove_file(&tmp_path);
        return FlacWriteResult::failure(format!("Atomic rename over original file failed: {}", e));
    }

    // Optional sibling .lrc export (also written atomically)
    let mut exported_lrc_path: Option<String> = None;
    if request.export_lrc_file {
        if let Some(ref lrc) = request.bilingual_lrc {
            let lrc_target = src_path.with_extension("lrc");
            let lrc_tmp = src_path.with_extension("lrc.tmp");
            if let Ok(mut f) = fs::File::create(&lrc_tmp) {
                let normalized = lrc.replace("\r\n", "\n");
                if f.write_all(normalized.as_bytes()).is_ok() && f.sync_all().is_ok() {
                    drop(f);
                    if fs::rename(&lrc_tmp, &lrc_target).is_ok() {
                        exported_lrc_path = Some(lrc_target.to_string_lossy().to_string());
                    } else {
                        let _ = fs::remove_file(&lrc_tmp);
                    }
                } else {
                    let _ = fs::remove_file(&lrc_tmp);
                }
            }
        }
    }

    let updated_track = scan_single_file(request.file_path, request.artwork_cache_dir);

    FlacWriteResult {
        success: true,
        error_message: None,
        backup_path,
        exported_lrc_path,
        verified_duration_ms,
        verified_sample_rate,
        verified_bit_depth,
        verified_channels,
        verified_has_cover,
        verified_lyrics_length,
        updated_track,
    }
}

#[cfg(test)]
mod tests {
    use super::*;
    use tempfile::tempdir;

    #[test]
    fn test_atomic_flac_injection_and_readback_verification() {
        let dir = tempdir().expect("create tempdir");
        let flac_path = dir.path().join("Test Artist - Lossless Song.flac");
        let cache_dir = dir.path().join("art_cache");

        assert!(generate_test_flac_file(
            flac_path.to_string_lossy().to_string(),
            44_100,
            44_100 * 10, // 10 seconds
        ));

        let cover_png = generate_test_cover_png(1500, 1500, 0xFF0A_84FF);
        let bilingual_lrc = "\
[ti:Lossless Song]
[ar:Test Artist]
[00:01.00]Hello lossless world
[00:01.00]你好，无损音乐世界
[00:05.50]Crystal clear liquid glass
[00:05.50]晶莹剔透的液态玻璃
";

        let res = write_flac_metadata_atomic(FlacWriteRequest {
            file_path: flac_path.to_string_lossy().to_string(),
            title: Some("Lossless Song (Remastered)".to_string()),
            artist: Some("Test Artist".to_string()),
            album: Some("Liquid Sessions".to_string()),
            album_artist: Some("Test Artist".to_string()),
            year: Some(2026),
            bilingual_lrc: Some(bilingual_lrc.to_string()),
            cover_bytes: Some(cover_png),
            max_cover_dimension: 800, // Should resize from 1500x1500 -> 800x800
            export_lrc_file: true,
            create_backup: true,
            artwork_cache_dir: Some(cache_dir.to_string_lossy().to_string()),
        });

        assert!(res.success, "Expected success, got: {:?}", res.error_message);
        assert_eq!(res.verified_duration_ms, 10_000);
        assert_eq!(res.verified_sample_rate, Some(44_100));
        assert_eq!(res.verified_bit_depth, Some(16));
        assert_eq!(res.verified_channels, Some(2));
        assert!(res.verified_has_cover);
        assert!(res.verified_lyrics_length > 50);

        // Verify .bak backup and .lrc sidecar exist
        let bak_path = res.backup_path.expect("backup path");
        assert!(Path::new(&bak_path).is_file());
        let lrc_path = res.exported_lrc_path.expect("exported lrc path");
        assert!(Path::new(&lrc_path).is_file());

        // Verify updated_track reflects new tags, embedded lyrics, and cached cover artwork
        let track = res.updated_track.expect("updated ScannedTrack");
        assert_eq!(track.title, "Lossless Song (Remastered)");
        assert_eq!(track.album, "Liquid Sessions");
        assert_eq!(track.year, Some(2026));
        assert!(track
            .embedded_lyrics
            .as_deref()
            .unwrap_or("")
            .contains("晶莹剔透的液态玻璃"));
        assert!(track.artwork_cache_path.is_some());
    }

    #[test]
    fn test_atomic_flac_rejects_non_flac_without_corrupting_file() {
        let dir = tempdir().expect("create tempdir");
        let wav_path = dir.path().join("NotAFlac.wav");
        let original_bytes = b"RIFF\x24\x00\x00\x00WAVEfmt ";
        fs::write(&wav_path, original_bytes).expect("write dummy wav");

        let res = write_flac_metadata_atomic(FlacWriteRequest {
            file_path: wav_path.to_string_lossy().to_string(),
            title: Some("Should Fail".to_string()),
            artist: None,
            album: None,
            album_artist: None,
            year: None,
            bilingual_lrc: Some("[00:01.00]Test".to_string()),
            cover_bytes: None,
            max_cover_dimension: 1200,
            export_lrc_file: false,
            create_backup: false,
            artwork_cache_dir: None,
        });

        assert!(!res.success);
        // Verify original file is untouched byte-for-byte
        let after_bytes = fs::read(&wav_path).expect("read original file");
        assert_eq!(after_bytes.as_slice(), original_bytes);
    }

    #[test]
    fn test_atomic_flac_preserves_audio_frames_byte_for_byte() {
        let dir = tempdir().expect("create tempdir");
        let flac_path = dir.path().join("BitPerfect.flac");

        assert!(generate_test_flac_file(
            flac_path.to_string_lossy().to_string(),
            96_000,
            96_000 * 5,
        ));

        let orig_bytes = fs::read(&flac_path).expect("read original flac");
        // Audio frames start at offset 50 in generate_test_flac_file (4 magic + 38 streaminfo + 8 padding)
        let orig_audio_frames = &orig_bytes[50..];

        let cover_png = generate_test_cover_png(600, 600, 0xFF8E_54E9);
        let res = write_flac_metadata_atomic(FlacWriteRequest {
            file_path: flac_path.to_string_lossy().to_string(),
            title: Some("Bit Perfect Hi-Res".to_string()),
            artist: Some("Audiophile".to_string()),
            album: Some("96kHz 24bit".to_string()),
            album_artist: None,
            year: Some(2026),
            bilingual_lrc: Some("[00:01.00]Pure audio\n[00:01.00]纯净音频".to_string()),
            cover_bytes: Some(cover_png),
            max_cover_dimension: 500,
            export_lrc_file: false,
            create_backup: true,
            artwork_cache_dir: None,
        });

        assert!(res.success, "Expected success, got: {:?}", res.error_message);
        let new_bytes = fs::read(&flac_path).expect("read updated flac");
        assert!(
            new_bytes.ends_with(orig_audio_frames),
            "Audio frames after metadata blocks must remain 100% bit-perfect!"
        );
    }
}
