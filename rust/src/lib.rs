//! Rust core for Soulection Radio, called from Swift (import AppCore).
//!
//! - image_palette: main colors of a show's cover, for the player's colors.
//! - SearchIndex: instant search across the tracklists of shows you've opened.

uniffi::setup_scaffolding!();

use std::sync::Mutex;

/// Version of this Rust core.
#[uniffi::export]
pub fn core_version() -> String {
    format!("app_core {}", env!("CARGO_PKG_VERSION"))
}

#[derive(Debug, thiserror::Error, uniffi::Error)]
pub enum CoreError {
    #[error("{0}")]
    Failed(String),
}

fn fail<E: std::fmt::Display>(e: E) -> CoreError {
    CoreError::Failed(e.to_string())
}

#[derive(uniffi::Record, Debug, Clone, PartialEq)]
pub struct Rgb {
    pub r: u8,
    pub g: u8,
    pub b: u8,
}

/// Main colors of an image (JPEG/PNG/WebP bytes), most common first.
#[uniffi::export]
pub fn image_palette(bytes: Vec<u8>, count: u32) -> Result<Vec<Rgb>, CoreError> {
    let img = image::load_from_memory(&bytes).map_err(fail)?.thumbnail(64, 64).to_rgb8();
    let mut buckets = std::collections::HashMap::<u16, (u32, [u64; 3])>::new();
    for p in img.pixels() {
        let [r, g, b] = p.0;
        // 4 bits per channel: similar colors share a bucket.
        let key = ((r as u16 >> 4) << 8) | ((g as u16 >> 4) << 4) | (b as u16 >> 4);
        let e = buckets.entry(key).or_insert((0, [0; 3]));
        e.0 += 1;
        e.1[0] += r as u64;
        e.1[1] += g as u64;
        e.1[2] += b as u64;
    }
    let mut sorted: Vec<_> = buckets.into_values().collect();
    sorted.sort_by_key(|e| std::cmp::Reverse(e.0));
    let mut out: Vec<Rgb> = Vec::new();
    for (n, sum) in sorted {
        let c = Rgb { r: (sum[0] / n as u64) as u8, g: (sum[1] / n as u64) as u8, b: (sum[2] / n as u64) as u8 };
        // Skip colors too close to one already picked.
        let close = out.iter().any(|o| {
            let d = |a: u8, b: u8| (a as i32 - b as i32).abs();
            d(o.r, c.r) + d(o.g, c.g) + d(o.b, c.b) < 60
        });
        if !close {
            out.push(c);
        }
        if out.len() == count as usize {
            break;
        }
    }
    Ok(out)
}

#[derive(uniffi::Record, Debug, Clone)]
pub struct SearchHit {
    pub id: String,
    pub score: u32,
}

/// Small in-memory search (tracklists, titles). Thousands of entries, instant.
#[derive(uniffi::Object)]
pub struct SearchIndex {
    docs: Mutex<Vec<(String, String)>>,
}

#[uniffi::export]
impl SearchIndex {
    #[uniffi::constructor]
    pub fn new() -> std::sync::Arc<Self> {
        std::sync::Arc::new(Self { docs: Mutex::new(Vec::new()) })
    }

    pub fn add(&self, id: String, text: String) {
        self.docs.lock().unwrap().push((id, text.to_lowercase()));
    }

    /// Entries containing every word of `query`; whole-word matches rank higher.
    pub fn search(&self, query: String, limit: u32) -> Vec<SearchHit> {
        let words: Vec<String> = query.to_lowercase().split_whitespace().map(String::from).collect();
        if words.is_empty() {
            return Vec::new();
        }
        let docs = self.docs.lock().unwrap();
        let mut hits: Vec<SearchHit> = docs
            .iter()
            .filter_map(|(id, text)| {
                let mut score = 0;
                for w in &words {
                    if !text.contains(w.as_str()) {
                        return None;
                    }
                    score += 1 + text.split(|c: char| !c.is_alphanumeric()).filter(|t| t == w).count() as u32 * 2;
                }
                Some(SearchHit { id: id.clone(), score })
            })
            .collect();
        hits.sort_by_key(|h| std::cmp::Reverse(h.score));
        hits.truncate(limit as usize);
        hits
    }
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn version_names_the_crate() {
        assert!(core_version().starts_with("app_core "));
    }

    #[test]
    fn search_finds_artist() {
        let idx = SearchIndex::new();
        idx.add("ep1".into(), "Joe Kay - Intro / Sango - Hours".into());
        idx.add("ep2".into(), "Esta - Something".into());
        let hits = idx.search("sango".into(), 10);
        assert_eq!(hits.len(), 1);
        assert_eq!(hits[0].id, "ep1");
    }


    #[test]
    fn palette_from_png() {
        let mut img = image::RgbImage::new(8, 8);
        for (x, _, p) in img.enumerate_pixels_mut() {
            *p = if x < 6 { image::Rgb([200, 30, 30]) } else { image::Rgb([20, 20, 220]) };
        }
        let mut bytes = Vec::new();
        img.write_to(&mut std::io::Cursor::new(&mut bytes), image::ImageFormat::Png).unwrap();
        let colors = image_palette(bytes, 2).unwrap();
        assert_eq!(colors.len(), 2);
        assert!(colors[0].r > 150);
    }
}
