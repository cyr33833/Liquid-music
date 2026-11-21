use std::fs;
use std::io::Write;
use std::path::{Path, PathBuf};
use std::time::{Instant, UNIX_EPOCH};

use flutter_rust_bridge::frb;
use lofty::file::{AudioFile, TaggedFileExt};
use lofty::picture::PictureType;
use lofty::probe::Probe;
use lofty::tag::{Accessor, ItemKey};
use sha2::{Digest, Sha256};
use walkdir::WalkDir;

use crate::api::system::extract_dominant_color_argb;

#[derive(Debug, Clone, serde::Serialize, serde::Deserialize, PartialEq, Eq)]
pub struct ScannedTrack {
    pub id: String,
    pub file_path: String,
    pub parent_dir: String,
    pub file_name: String,
    pub file_size: u64,
    pub modified_ms: u64,
    pub title: String,
    pub artist: String,
    pub album: String,
    pub album_artist: Option<String>,
    pub genre: Option<String>,
    pub track_number: Option<u32>,
    pub disc_number: Option<u32>,
    pub year: Option<u32>,
    pub duration_ms: u64,
    pub format: String,
    pub sample_rate: Option<u32>,
    pub bit_depth: Option<u8>,
    pub bitrate_kbps: Option<u32>,
    pub channels: Option<u8>,
    pub embedded_lyrics: Option<String>,
    pub artwork_cache_path: Option<String>,
    pub seed_color_argb: u32,
}

#[derive(Debug, Clone, serde::Serialize, serde::Deserialize)]
pub struct ScanSummary {
    pub root_dir: String,
    pub total_files_checked: u32,
    pub elapsed_ms: u64,
    pub tracks: Vec<ScannedTrack>,
}

const SUPPORTED_EXTENSIONS: &[&str] = &[
    "flac", "mp3", "wav", "aac", "m4a", "ogg", "opus",
];

fn is_supported_audio_path(path: &Path) -> bool {
    path.extension()
        .and_then(|ext| ext.to_str())
        .map(|ext| {
            let lower = ext.to_ascii_lowercase();
            SUPPORTED_EXTENSIONS.contains(&lower.as_str())
        })
        .unwrap_or(false)
}

fn compute_id_hash(input: &str) -> String {
    let mut hasher = Sha256::new();
    hasher.update(input.as_bytes());
    let digest = hasher.finalize();
    digest[..8]
        .iter()
        .map(|b| format!("{:02x}", b))
        .collect::<String>()
}

fn deterministic_seed_from_text(text: &str) -> u32 {
    const PALETTE: &[u32] = &[
        0xFF0A_84FF,
        0xFF8E_54E9,
        0xFFE6_6828,
        0xFF1E_9E6A,
        0xFFD8_3B68,
        0xFF2B_88D8,
        0xFF9B_51E0,
        0xFF00_A389,
    ];
    let mut hash: u64 = 14695981039346656037;
    for b in text.as_bytes() {
        hash ^= *b as u64;
        hash = hash.wrapping_mul(1099511628211);
    }
    PALETTE[(hash as usize) % PALETTE.len()]
}

fn parse_filename_artist_title(stem: &str) -> (Option<String>, String) {
    if let Some((left, right)) = stem.split_once(" - ") {
        let artist = left.trim();
        let title = right.trim();
        if !artist.is_empty() && !title.is_empty() {
            return (Some(artist.to_string()), title.to_string());
        }
    }
    (None, stem.trim().to_string())
}

fn extract_picture_and_seed(
    pictures: &[lofty::picture::Picture],
    cache_dir: Option<&Path>,
    fallback_key: &str,
) -> (Option<String>, u32) {
    let chosen = pictures
        .iter()
        .find(|p| p.pic_type() == PictureType::CoverFront)
        .or_else(|| pictures.first());

    let Some(pic) = chosen else {
        return (None, deterministic_seed_from_text(fallback_key));
    };

    let data = pic.data();
    if data.is_empty() {
        return (None, deterministic_seed_from_text(fallback_key));
    }

    let seed_color = match image::load_from_memory(data) {
        Ok(img) => {
            let thumb = img.thumbnail(32, 32).to_rgba8();
            extract_dominant_color_argb(thumb.into_raw())
        }
        Err(_) => deterministic_seed_from_text(fallback_key),
    };

    let cached_path = cache_dir.and_then(|dir| {
        if fs::create_dir_all(dir).is_err() {
            return None;
        }
        let mut hasher = Sha256::new();
        hasher.update(data);
        let hash_hex = hasher
            .finalize()
            .iter()
            .take(10)
            .map(|b| format!("{:02x}", b))
            .collect::<String>();
        let ext = match pic.mime_type().map(|m| m.as_str()) {
            Some("image/png") => "png",
            Some("image/webp") => "webp",
            _ => "jpg",
        };
        let target: PathBuf = dir.join(format!("art_{}.{}", hash_hex, ext));
        if !target.exists() {
            if let Ok(mut file) = fs::File::create(&target) {
                let _ = file.write_all(data);
            }
        }
        Some(target.to_string_lossy().to_string())
    });

    (cached_path, seed_color)
}

fn read_sibling_lrc(audio_path: &Path) -> Option<String> {
    let lrc_path = audio_path.with_extension("lrc");
    if lrc_path.is_file() {
        if let Ok(text) = fs::read_to_string(&lrc_path) {
            let trimmed = text.trim();
            if !trimmed.is_empty() {
                return Some(trimmed.to_string());
            }
        }
    }
    None
}

pub fn scan_single_file(
    file_path: String,
    artwork_cache_dir: Option<String>,
) -> Option<ScannedTrack> {
    let path = Path::new(&file_path);
    if !path.is_file() || !is_supported_audio_path(path) {
        return None;
    }

    let metadata = fs::metadata(path).ok()?;
    let file_size = metadata.len();
    let modified_ms = metadata
        .modified()
        .ok()
        .and_then(|t| t.duration_since(UNIX_EPOCH).ok())
        .map(|d| d.as_millis() as u64)
        .unwrap_or(0);

    let file_name = path
        .file_name()
        .and_then(|n| n.to_str())
        .unwrap_or("Unknown")
        .to_string();
    let stem = path
        .file_stem()
        .and_then(|s| s.to_str())
        .unwrap_or("Unknown");
    let parent_dir = path
        .parent()
        .map(|p| p.to_string_lossy().to_string())
        .unwrap_or_default();
    let parent_folder_name = path
        .parent()
        .and_then(|p| p.file_name())
        .and_then(|n| n.to_str())
        .unwrap_or("Unknown Album");

    let ext_upper = path
        .extension()
        .and_then(|e| e.to_str())
        .unwrap_or("AUDIO")
        .to_ascii_uppercase();

    let (fallback_artist, fallback_title) = parse_filename_artist_title(stem);
    let cache_dir_path = artwork_cache_dir.as_deref().map(Path::new);

    let tagged_file = Probe::open(path).ok().and_then(|p| p.read().ok());

    if let Some(tagged) = tagged_file {
        let props = tagged.properties();
        let duration_ms = props.duration().as_millis() as u64;
        let sample_rate = props.sample_rate();
        let bit_depth = props.bit_depth();
        let bitrate_kbps = props.audio_bitrate().or_else(|| props.overall_bitrate());
        let channels = props.channels();

        let primary_tag = tagged.primary_tag().or_else(|| tagged.first_tag());

        let mut title = fallback_title.clone();
        let mut artist = fallback_artist
            .clone()
            .unwrap_or_else(|| "Unknown Artist".to_string());
        let mut album = parent_folder_name.to_string();
        let mut album_artist: Option<String> = None;
        let mut genre: Option<String> = None;
        let mut track_number: Option<u32> = None;
        let mut disc_number: Option<u32> = None;
        let mut year: Option<u32> = None;
        let mut embedded_lyrics: Option<String> = None;
        let mut pictures: &[lofty::picture::Picture] = &[];

        if let Some(tag) = primary_tag {
            if let Some(t) = tag.title() {
                let trimmed = t.trim();
                if !trimmed.is_empty() {
                    title = trimmed.to_string();
                }
            }
            if let Some(a) = tag.artist() {
                let trimmed = a.trim();
                if !trimmed.is_empty() {
                    artist = trimmed.to_string();
                }
            }
            if let Some(al) = tag.album() {
                let trimmed = al.trim();
                if !trimmed.is_empty() {
                    album = trimmed.to_string();
                }
            }
            album_artist = tag
                .get_string(&ItemKey::AlbumArtist)
                .map(|s| s.trim().to_string())
                .filter(|s| !s.is_empty());
            genre = tag
                .genre()
                .map(|s| s.trim().to_string())
                .filter(|s| !s.is_empty());
            track_number = tag.track();
            disc_number = tag.disk();
            year = tag.year();

            embedded_lyrics = tag
                .get_string(&ItemKey::Lyrics)
                .map(|s| s.trim().to_string())
                .filter(|s| !s.is_empty());

            pictures = tag.pictures();
        }

        if embedded_lyrics.is_none() {
            embedded_lyrics = read_sibling_lrc(path);
        }

        let fallback_key = format!("{}::{}", artist, album);
        let (artwork_cache_path, seed_color_argb) =
            extract_picture_and_seed(pictures, cache_dir_path, &fallback_key);

        let normalized_path = path.to_string_lossy().to_string();
        return Some(ScannedTrack {
            id: compute_id_hash(&normalized_path),
            file_path: normalized_path,
            parent_dir,
            file_name,
            file_size,
            modified_ms,
            title,
            artist,
            album,
            album_artist,
            genre,
            track_number,
            disc_number,
            year,
            duration_ms,
            format: ext_upper,
            sample_rate,
            bit_depth,
            bitrate_kbps,
            channels,
            embedded_lyrics,
            artwork_cache_path,
            seed_color_argb,
        });
    }

    // Fallback when tags are malformed or file is raw stream
    let normalized_path = path.to_string_lossy().to_string();
    let artist = fallback_artist.unwrap_or_else(|| "Unknown Artist".to_string());
    let album = parent_folder_name.to_string();
    let fallback_key = format!("{}::{}", artist, album);
    Some(ScannedTrack {
        id: compute_id_hash(&normalized_path),
        file_path: normalized_path,
        parent_dir,
        file_name,
        file_size,
        modified_ms,
        title: fallback_title,
        artist,
        album,
        album_artist: None,
        genre: None,
        track_number: None,
        disc_number: None,
        year: None,
        duration_ms: 0,
        format: ext_upper,
        sample_rate: None,
        bit_depth: None,
        bitrate_kbps: None,
        channels: None,
        embedded_lyrics: read_sibling_lrc(path),
        artwork_cache_path: None,
        seed_color_argb: deterministic_seed_from_text(&fallback_key),
    })
}

pub fn scan_directory(
    root_dir: String,
    artwork_cache_dir: Option<String>,
) -> ScanSummary {
    let start = Instant::now();
    let root = Path::new(&root_dir);
    if !root.exists() {
        return ScanSummary {
            root_dir,
            total_files_checked: 0,
            elapsed_ms: 0,
            tracks: Vec::new(),
        };
    }

    let mut total_files_checked: u32 = 0;
    let mut tracks = Vec::new();

    for entry in WalkDir::new(root)
        .follow_links(true)
        .max_depth(8)
        .into_iter()
        .filter_map(|e| e.ok())
    {
        let path = entry.path();
        if !path.is_file() {
            continue;
        }
        total_files_checked += 1;
        if !is_supported_audio_path(path) {
            continue;
        }
        if let Some(track) = scan_single_file(
            path.to_string_lossy().to_string(),
            artwork_cache_dir.clone(),
        ) {
            tracks.push(track);
        }
    }

    tracks.sort_by(|a, b| {
        a.artist
            .to_lowercase()
            .cmp(&b.artist.to_lowercase())
            .then_with(|| a.album.to_lowercase().cmp(&b.album.to_lowercase()))
            .then_with(|| a.track_number.unwrap_or(999).cmp(&b.track_number.unwrap_or(999)))
            .then_with(|| a.title.to_lowercase().cmp(&b.title.to_lowercase()))
    });

    ScanSummary {
        root_dir,
        total_files_checked,
        elapsed_ms: start.elapsed().as_millis() as u64,
        tracks,
    }
}

/// Generates a valid 44.1 kHz 16-bit Stereo PCM WAV audio file at [file_path]
/// with a gentle A4/E5 harmonic sine wave so automated tests can verify real
/// directory scanning, tag extraction, and audio playback without external fixtures.
#[frb(sync)]
pub fn generate_test_wav_file(file_path: String, duration_ms: u32) -> bool {
    let sample_rate: u32 = 44_100;
    let channels: u16 = 2;
    let bits_per_sample: u16 = 16;
    let total_frames = ((sample_rate as u64 * duration_ms as u64) / 1000) as u32;
    let bytes_per_sample = (bits_per_sample / 8) as u32;
    let data_size = total_frames * (channels as u32) * bytes_per_sample;
    let riff_size = 36 + data_size;
    let byte_rate = sample_rate * (channels as u32) * bytes_per_sample;
    let block_align = channels * (bits_per_sample / 8);

    let path = Path::new(&file_path);
    if let Some(parent) = path.parent() {
        let _ = fs::create_dir_all(parent);
    }

    let Ok(mut file) = fs::File::create(path) else {
        return false;
    };

    let mut header = Vec::with_capacity(44);
    header.extend_from_slice(b"RIFF");
    header.extend_from_slice(&riff_size.to_le_bytes());
    header.extend_from_slice(b"WAVE");
    header.extend_from_slice(b"fmt ");
    header.extend_from_slice(&16u32.to_le_bytes());
    header.extend_from_slice(&1u16.to_le_bytes()); // PCM
    header.extend_from_slice(&channels.to_le_bytes());
    header.extend_from_slice(&sample_rate.to_le_bytes());
    header.extend_from_slice(&byte_rate.to_le_bytes());
    header.extend_from_slice(&block_align.to_le_bytes());
    header.extend_from_slice(&bits_per_sample.to_le_bytes());
    header.extend_from_slice(b"data");
    header.extend_from_slice(&data_size.to_le_bytes());

    if file.write_all(&header).is_err() {
        return false;
    }

    let mut pcm_buf = Vec::with_capacity(data_size as usize);
    for frame in 0..total_frames {
        let t = frame as f32 / sample_rate as f32;
        let sample_f = (2.0 * std::f32::consts::PI * 440.0 * t).sin() * 0.25
            + (2.0 * std::f32::consts::PI * 659.25 * t).sin() * 0.15;
        let sample_i16 = (sample_f * i16::MAX as f32) as i16;
        let bytes = sample_i16.to_le_bytes();
        pcm_buf.extend_from_slice(&bytes);
        pcm_buf.extend_from_slice(&bytes);
    }

    file.write_all(&pcm_buf).is_ok()
}

#[cfg(test)]
mod tests {
    use super::*;
    use tempfile::tempdir;

    #[test]
    fn test_scan_generated_wav_directory() {
        let dir = tempdir().expect("create temp dir");
        let wav_path = dir.path().join("Pink Floyd - Time.wav");
        let lrc_path = dir.path().join("Pink Floyd - Time.lrc");

        assert!(generate_test_wav_file(
            wav_path.to_string_lossy().to_string(),
            500,
        ));
        fs::write(
            &lrc_path,
            "[00:00.10] Ticking away\n[00:00.10] 滴答流逝的时光\n",
        )
        .expect("write sibling lrc");

        let summary = scan_directory(
            dir.path().to_string_lossy().to_string(),
            Some(dir.path().join("cache").to_string_lossy().to_string()),
        );

        assert_eq!(summary.tracks.len(), 1);
        let track = &summary.tracks[0];
        assert_eq!(track.artist, "Pink Floyd");
        assert_eq!(track.title, "Time");
        assert_eq!(track.format, "WAV");
        assert!(track.duration_ms >= 450 && track.duration_ms <= 550);
        assert_eq!(track.sample_rate, Some(44_100));
        assert!(track
            .embedded_lyrics
            .as_deref()
            .unwrap_or("")
            .contains("滴答流逝的时光"));
    }
}
