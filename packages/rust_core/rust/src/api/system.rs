use flutter_rust_bridge::frb;
use sha2::{Digest, Sha256};

#[derive(Debug, Clone, PartialEq, Eq)]
pub struct RustCoreStatus {
    pub version: String,
    pub lofty_ready: bool,
    pub supported_formats: Vec<String>,
    pub target_arch: String,
}

#[frb(sync)]
pub fn get_rust_core_status() -> RustCoreStatus {
    RustCoreStatus {
        version: env!("CARGO_PKG_VERSION").to_string(),
        lofty_ready: true,
        supported_formats: vec![
            "FLAC".to_string(),
            "WAV".to_string(),
            "MP3".to_string(),
            "AAC".to_string(),
            "M4A".to_string(),
            "OGG".to_string(),
            "OPUS".to_string(),
        ],
        target_arch: std::env::consts::ARCH.to_string(),
    }
}

/// Extracts a dominant, vibrant ARGB seed color from raw RGBA pixel bytes.
/// Filters out near-black, near-white, and transparent pixels so the resulting
/// seed drives `seededColorScheme` with rich chromatic character.
#[frb(sync)]
pub fn extract_dominant_color_argb(rgba_bytes: Vec<u8>) -> u32 {
    if rgba_bytes.len() < 4 {
        return 0xFF007AFF;
    }

    let mut weighted_r: u64 = 0;
    let mut weighted_g: u64 = 0;
    let mut weighted_b: u64 = 0;
    let mut total_weight: u64 = 0;

    for chunk in rgba_bytes.chunks_exact(4) {
        let r = chunk[0] as u64;
        let g = chunk[1] as u64;
        let b = chunk[2] as u64;
        let a = chunk[3] as u64;
        if a < 128 {
            continue;
        }
        let max_c = r.max(g).max(b);
        let min_c = r.min(g).min(b);
        if max_c < 24 || min_c > 235 {
            continue;
        }
        let chroma = max_c - min_c;
        let weight = 1 + chroma * 2;
        weighted_r += r * weight;
        weighted_g += g * weight;
        weighted_b += b * weight;
        total_weight += weight;
    }

    if total_weight == 0 {
        return 0xFF007AFF;
    }

    let final_r = (weighted_r / total_weight).min(255) as u32;
    let final_g = (weighted_g / total_weight).min(255) as u32;
    let final_b = (weighted_b / total_weight).min(255) as u32;

    0xFF00_0000 | (final_r << 16) | (final_g << 8) | final_b
}

/// Computes lowercase hex-encoded SHA-256 digest using Rust `sha2` crate.
#[frb(sync)]
pub fn sha256_hex_digest(data: Vec<u8>) -> String {
    let mut hasher = Sha256::new();
    hasher.update(&data);
    hasher
        .finalize()
        .iter()
        .map(|b| format!("{:02x}", b))
        .collect::<String>()
}

/// Computes RFC 2104 HMAC-SHA256 raw digest bytes using Rust `sha2` crate.
#[frb(sync)]
pub fn hmac_sha256_digest(key: Vec<u8>, message: Vec<u8>) -> Vec<u8> {
    let mut key_block = [0u8; 64];
    if key.len() > 64 {
        let mut h = Sha256::new();
        h.update(&key);
        let hashed = h.finalize();
        key_block[..32].copy_from_slice(&hashed);
    } else {
        key_block[..key.len()].copy_from_slice(&key);
    }

    let mut ipad = [0x36u8; 64];
    let mut opad = [0x5cu8; 64];
    for i in 0..64 {
        ipad[i] ^= key_block[i];
        opad[i] ^= key_block[i];
    }

    let mut inner = Sha256::new();
    inner.update(ipad);
    inner.update(&message);
    let inner_digest = inner.finalize();

    let mut outer = Sha256::new();
    outer.update(opad);
    outer.update(inner_digest);
    outer.finalize().to_vec()
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn test_get_rust_core_status() {
        let status = get_rust_core_status();
        assert_eq!(status.version, "0.1.0");
        assert!(status.lofty_ready);
        assert!(status.supported_formats.contains(&"FLAC".to_string()));
    }

    #[test]
    fn test_extract_dominant_color_argb() {
        let mut pixels = Vec::new();
        for _ in 0..16 {
            pixels.extend_from_slice(&[20, 120, 220, 255]);
        }
        let argb = extract_dominant_color_argb(pixels);
        assert_eq!(argb, 0xFF14_78DC);
    }
}
