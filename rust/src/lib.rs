//! Rust core for Soulection Radio, called from Swift (import AppCore).
//!
//! - image_palette: main colors of a show's cover (kept for older callers).
//! - cover_swatches: a cover's colors as the eye sees them, for the app's show colors.
//! - SearchIndex: instant search across the tracklists of shows you've opened; small typos
//!   still match.
//! - SmartMix: Smart Mixtape's picks, songs related to your Likes.

uniffi::setup_scaffolding!();

use std::sync::Mutex;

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

/// One of a cover's colors: how much of the cover it is (`weight`), how colorful (`chroma`,
/// OKLab, 0 for greys) and its hue in degrees.
#[derive(uniffi::Record, Debug, Clone, PartialEq)]
pub struct Swatch {
    pub rgb: Rgb,
    pub weight: f64,
    pub chroma: f64,
    pub hue: f64,
}

fn srgb_to_linear(v: u8) -> f64 {
    let c = v as f64 / 255.0;
    if c <= 0.04045 { c / 12.92 } else { ((c + 0.055) / 1.055).powf(2.4) }
}

fn oklab(r: u8, g: u8, b: u8) -> [f64; 3] {
    let (r, g, b) = (srgb_to_linear(r), srgb_to_linear(g), srgb_to_linear(b));
    let l = (0.4122214708 * r + 0.5363325363 * g + 0.0514459929 * b).cbrt();
    let m = (0.2119034982 * r + 0.6806995451 * g + 0.1073969566 * b).cbrt();
    let s = (0.0883024619 * r + 0.2817188376 * g + 0.6299787005 * b).cbrt();
    [
        0.2104542553 * l + 0.7936177850 * m - 0.0040720468 * s,
        1.9779984951 * l - 2.4285922050 * m + 0.4505937099 * s,
        0.0259040371 * l + 0.7827717662 * m - 0.8086757660 * s,
    ]
}

/// A cover's colors, the biggest first. White text and logos and near-black edges are left
/// out; colorful pixels and the middle of the cover count more; colors are grouped in OKLab
/// (as the eye sees them), so pink and orange stay apart instead of averaging to brown.
#[uniffi::export]
pub fn cover_swatches(bytes: Vec<u8>, count: u32) -> Result<Vec<Swatch>, CoreError> {
    let img = image::load_from_memory(&bytes).map_err(fail)?.thumbnail(64, 64).to_rgb8();
    let (w, h) = (img.width() as f64, img.height() as f64);
    let mut pts: Vec<([f64; 3], f64, [u8; 3])> = Vec::new();
    for (x, y, p) in img.enumerate_pixels() {
        let [r, g, b] = p.0;
        let hi = r.max(g).max(b) as f64;
        let lo = r.min(g).min(b) as f64;
        let sat = if hi == 0.0 { 0.0 } else { (hi - lo) / hi };
        if lo > 205.0 && sat < 0.2 { continue; } // white text, logos
        if hi < 28.0 { continue; } // near-black edges
        let lab = oklab(r, g, b);
        let chroma = (lab[1] * lab[1] + lab[2] * lab[2]).sqrt();
        let dx = (x as f64 - w / 2.0) / (w / 2.0);
        let dy = (y as f64 - h / 2.0) / (h / 2.0);
        let center = 1.0 - 0.5 * (dx * dx + dy * dy).sqrt().min(1.0);
        pts.push((lab, (0.25 + (chroma / 0.15).min(1.0)) * center, [r, g, b]));
    }
    if pts.is_empty() {
        return Ok(Vec::new());
    }
    let k = (count.max(1) as usize).min(pts.len());
    // Start from colors spread through the picture (deterministic), then refine.
    let mut cent: Vec<[f64; 3]> = (0..k).map(|i| pts[i * pts.len() / k].0).collect();
    let mut assign = vec![0usize; pts.len()];
    for _ in 0..20 {
        for (i, p) in pts.iter().enumerate() {
            let mut best = 0;
            let mut bd = f64::MAX;
            for (j, c) in cent.iter().enumerate() {
                let d = (p.0[0] - c[0]).powi(2) + (p.0[1] - c[1]).powi(2) + (p.0[2] - c[2]).powi(2);
                if d < bd { bd = d; best = j; }
            }
            assign[i] = best;
        }
        let mut sums = vec![([0.0f64; 3], 0.0f64); k];
        for (i, p) in pts.iter().enumerate() {
            let s = &mut sums[assign[i]];
            for (sum, v) in s.0.iter_mut().zip(p.0) { *sum += v * p.1; }
            s.1 += p.1;
        }
        for (c, s) in cent.iter_mut().zip(&sums) {
            if s.1 > 0.0 {
                *c = [s.0[0] / s.1, s.0[1] / s.1, s.0[2] / s.1];
            }
        }
    }
    let mut out: Vec<Swatch> = Vec::new();
    for (j, c) in cent.iter().enumerate() {
        let mut wsum = 0.0;
        let mut rgb = [0.0f64; 3];
        for (i, p) in pts.iter().enumerate() {
            if assign[i] != j { continue; }
            wsum += p.1;
            for (sum, v) in rgb.iter_mut().zip(p.2) { *sum += v as f64 * p.1; }
        }
        if wsum <= 0.0 { continue; }
        out.push(Swatch {
            rgb: Rgb { r: (rgb[0] / wsum).round() as u8, g: (rgb[1] / wsum).round() as u8, b: (rgb[2] / wsum).round() as u8 },
            weight: wsum,
            chroma: (c[1] * c[1] + c[2] * c[2]).sqrt(),
            hue: c[2].atan2(c[1]).to_degrees().rem_euclid(360.0),
        });
    }
    out.sort_by(|a, b| b.weight.partial_cmp(&a.weight).unwrap_or(std::cmp::Ordering::Equal));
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

    /// Entries matching every word of `query`. A word matches when it's inside the entry,
    /// or (words of 4 letters or more) when a word of the entry is off by one letter (two for
    /// words of 8 or more): a missing, extra, wrong or swapped letter. Exact whole-word
    /// matches rank first, then exact parts of words, then near matches.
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
                let mut tokens: Option<Vec<&str>> = None;
                for w in &words {
                    let toks = tokens.get_or_insert_with(|| text.split(|c: char| !c.is_alphanumeric()).filter(|t| !t.is_empty()).collect());
                    if text.contains(w.as_str()) {
                        score += 4 + toks.iter().filter(|t| *t == w).count() as u32 * 4;
                        continue;
                    }
                    let n = w.chars().count();
                    if n < 4 {
                        return None;
                    }
                    let max = if n >= 8 { 2 } else { 1 };
                    if toks.iter().any(|t| near(w, t, max)) {
                        score += 1;
                    } else {
                        return None;
                    }
                }
                Some(SearchHit { id: id.clone(), score })
            })
            .collect();
        hits.sort_by_key(|h| std::cmp::Reverse(h.score));
        hits.truncate(limit as usize);
        hits
    }
}

/// True when `a` and `b` are at most `max` edits apart (insert, delete, replace, or swap two
/// letters next to each other). Also true when `a` is within reach of the start of `b`, so a
/// word still being typed with a typo matches.
fn near(a: &str, b: &str, max: usize) -> bool {
    let a: Vec<char> = a.chars().collect();
    let b: Vec<char> = b.chars().collect();
    if b.len() + max < a.len() {
        return false;
    }
    let (n, m) = (a.len(), b.len());
    let mut d = vec![vec![0usize; m + 1]; n + 1];
    for (i, row) in d.iter_mut().enumerate() { row[0] = i; }
    for (j, v) in d[0].iter_mut().enumerate() { *v = j; }
    for i in 1..=n {
        for j in 1..=m {
            let cost = if a[i - 1] == b[j - 1] { 0 } else { 1 };
            let mut v = (d[i - 1][j] + 1).min(d[i][j - 1] + 1).min(d[i - 1][j - 1] + cost);
            if i > 1 && j > 1 && a[i - 1] == b[j - 2] && a[i - 2] == b[j - 1] {
                v = v.min(d[i - 2][j - 2] + 1);
            }
            d[i][j] = v;
        }
    }
    // Whole word, or the start of it (a prefix as long as the query, give or take).
    (0..=m).filter(|&j| j + max >= n).any(|j| d[n][j] <= max && (j == m || j >= n.saturating_sub(max).max(4)))
}

/// A song for Smart Mixtape.
#[derive(uniffi::Record, Debug, Clone, PartialEq)]
pub struct SmartPick {
    pub path: String,
    pub start: f64,
}

struct MixTrack {
    path: String,
    start: f64,
    end: Option<f64>,
    artists: Vec<String>,
}

/// Smart Mixtape: songs related to your Likes, from every tracklist the app has seen.
#[derive(uniffi::Object)]
pub struct SmartMix {
    tracks: Mutex<Vec<MixTrack>>,
}

/// The separate artists in an artist line ("A x B feat. C" -> a, b, c).
fn split_artists(line: &str) -> Vec<String> {
    let mut s = format!(" {} ", line.to_lowercase());
    for sep in [" feat. ", " feat ", " ft. ", " ft ", " featuring ", " x ", " & ", " and ", " with ", " vs. ", " vs ", ",", "/", "+"] {
        s = s.replace(sep, "|");
    }
    let mut out: Vec<String> = s.split('|').map(|a| a.trim().to_string()).filter(|a| !a.is_empty()).collect();
    out.sort();
    out.dedup();
    out
}

#[uniffi::export]
impl SmartMix {
    #[uniffi::constructor]
    pub fn new() -> std::sync::Arc<Self> {
        std::sync::Arc::new(Self { tracks: Mutex::new(Vec::new()) })
    }

    /// Forgets every track (before adding them all again).
    pub fn clear(&self) {
        self.tracks.lock().unwrap().clear();
    }

    /// One song of a show: where it starts and (if known) where the next one starts.
    pub fn add(&self, path: String, start: f64, end: Option<f64>, artist: String) {
        if artist.trim().to_lowercase().starts_with("vo") && artist.trim().len() <= 3 {
            return;
        }
        let artists = split_artists(&artist);
        if artists.is_empty() {
            return;
        }
        self.tracks.lock().unwrap().push(MixTrack { path, start, end, artists });
    }

    /// How many different shows it knows.
    pub fn show_count(&self) -> u32 {
        let t = self.tracks.lock().unwrap();
        let mut paths: Vec<&str> = t.iter().map(|x| x.path.as_str()).collect();
        paths.sort();
        paths.dedup();
        paths.len() as u32
    }

    /// A song related to your Likes. `liked_artists`: the artist line of each Like.
    /// `skip_ids`: songs not to pick ("path#start", your Likes and what you heard lately).
    /// `avoid_path`: the show playing now. `seed`: any random number. None when there isn't
    /// enough to go on yet (fewer than `min_shows` shows or `min_likes` Likes).
    pub fn pick(&self, liked_artists: Vec<String>, skip_ids: Vec<String>, avoid_path: String, seed: u64, min_shows: u32, min_likes: u32) -> Option<SmartPick> {
        use std::collections::{HashMap, HashSet};
        if (liked_artists.len() as u32) < min_likes || self.show_count() < min_shows {
            return None;
        }
        let tracks = self.tracks.lock().unwrap();
        // How much you like each artist.
        let mut liked: HashMap<String, f64> = HashMap::new();
        for line in &liked_artists {
            for a in split_artists(line) {
                *liked.entry(a).or_insert(0.0) += 1.0;
            }
        }
        // Artists in each show.
        let mut shows: HashMap<&str, HashSet<&str>> = HashMap::new();
        for t in tracks.iter() {
            let e = shows.entry(t.path.as_str()).or_default();
            for a in &t.artists {
                e.insert(a.as_str());
            }
        }
        // Related: artists that play in the same shows as the ones you like.
        let mut related: HashMap<&str, f64> = HashMap::new();
        for artists in shows.values() {
            let pull: f64 = artists.iter().filter_map(|a| liked.get(*a)).sum();
            if pull <= 0.0 {
                continue;
            }
            let share = pull / artists.len() as f64;
            for a in artists {
                *related.entry(a).or_insert(0.0) += share;
            }
        }
        let skip: HashSet<&str> = skip_ids.iter().map(|s| s.as_str()).collect();
        let mut cands: Vec<(f64, usize)> = Vec::new();
        for (i, t) in tracks.iter().enumerate() {
            if t.path == avoid_path {
                continue;
            }
            let len = match t.end { Some(e) => e - t.start, None => continue };
            if t.start <= 0.0 || !(30.0..1800.0).contains(&len) {
                continue;
            }
            let id = format!("{}#{}", t.path, t.start.round() as i64);
            if skip.contains(id.as_str()) {
                continue;
            }
            let score: f64 = t.artists.iter().map(|a| 3.0 * liked.get(a).copied().unwrap_or(0.0) + related.get(a.as_str()).copied().unwrap_or(0.0)).sum();
            if score > 0.0 {
                cands.push((score, i));
            }
        }
        if cands.is_empty() {
            return None;
        }
        // The best 300, picked at random by score (so it varies, but leans to the closest).
        cands.sort_by(|a, b| b.0.partial_cmp(&a.0).unwrap_or(std::cmp::Ordering::Equal));
        cands.truncate(300);
        let total: f64 = cands.iter().map(|c| c.0.sqrt()).sum();
        // xorshift from the seed
        let mut x = seed | 1;
        x ^= x << 13; x ^= x >> 7; x ^= x << 17;
        let mut r = (x % 1_000_000) as f64 / 1_000_000.0 * total;
        for (score, i) in &cands {
            r -= score.sqrt();
            if r <= 0.0 {
                let t = &tracks[*i];
                return Some(SmartPick { path: t.path.clone(), start: t.start });
            }
        }
        let t = &tracks[cands[cands.len() - 1].1];
        Some(SmartPick { path: t.path.clone(), start: t.start })
    }
}

#[cfg(test)]
mod tests {
    use super::*;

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
    fn search_forgives_typos() {
        let idx = SearchIndex::new();
        idx.add("a".into(), "Chloe Bailey Timbaland - Treat Me".into());
        idx.add("b".into(), "Sango - Hours".into());
        let hits = idx.search("chloe timbalnd".into(), 10);
        assert_eq!(hits.len(), 1);
        assert_eq!(hits[0].id, "a");
        assert!(idx.search("sangp".into(), 10).len() == 1); // 5 letters, one off
        assert!(idx.search("sanj".into(), 10).len() == 1); // still typing "sang..", one off
        assert!(idx.search("sax".into(), 10).is_empty()); // short words must match exactly
        let exact = idx.search("timbaland".into(), 10);
        assert_eq!(exact[0].id, "a");
    }

    #[test]
    fn smart_mix_prefers_related() {
        let mix = SmartMix::new();
        for s in 0..25u32 {
            let path = format!("/episodes/{s}");
            mix.add(path.clone(), 60.0, Some(300.0), if s.is_multiple_of(2) { "Sango".into() } else { "Esta".into() });
            mix.add(path.clone(), 300.0, Some(600.0), if s.is_multiple_of(2) { "Kaytranada x Sango".into() } else { "Nobody".into() });
        }
        let likes: Vec<String> = (0..10).map(|_| "Sango".to_string()).collect();
        let mut related = 0;
        for seed in 1..200u64 {
            let p = mix.pick(likes.clone(), vec![], String::new(), seed * 7919, 20, 10).unwrap();
            let n: usize = p.path.trim_start_matches("/episodes/").parse().unwrap();
            if n.is_multiple_of(2) { related += 1; }
        }
        assert!(related > 150, "{related}");
        assert!(mix.pick(likes[..5].to_vec(), vec![], String::new(), 1, 20, 10).is_none());
    }

    #[test]
    fn splits_artists() {
        assert_eq!(split_artists("A x B feat. C"), vec!["a", "b", "c"]);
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
