// ---------- recipes ----------
use std::fs::File;
use std::sync::Mutex;

#[derive(Debug, thiserror::Error, uniffi::Error)]
pub enum CoreError {
    #[error("{0}")]
    Failed(String),
}

fn fail<E: std::fmt::Display>(e: E) -> CoreError {
    CoreError::Failed(e.to_string())
}

/// Loudness peaks (0.0-1.0) for a waveform scrubber, `buckets` values long.
#[uniffi::export]
pub fn waveform_peaks(path: String, buckets: u32) -> Result<Vec<f32>, CoreError> {
    use symphonia::core::audio::SampleBuffer;
    use symphonia::core::codecs::DecoderOptions;
    use symphonia::core::formats::FormatOptions;
    use symphonia::core::io::MediaSourceStream;
    use symphonia::core::meta::MetadataOptions;
    use symphonia::core::probe::Hint;

    let file = File::open(&path).map_err(fail)?;
    let mss = MediaSourceStream::new(Box::new(file), Default::default());
    let mut hint = Hint::new();
    if let Some(ext) = std::path::Path::new(&path).extension().and_then(|e| e.to_str()) {
        hint.with_extension(ext);
    }
    let probed = symphonia::default::get_probe()
        .format(&hint, mss, &FormatOptions::default(), &MetadataOptions::default())
        .map_err(fail)?;
    let mut format = probed.format;
    let track = format.default_track().ok_or_else(|| fail("no audio track"))?;
    let track_id = track.id;
    let mut decoder = symphonia::default::get_codecs()
        .make(&track.codec_params, &DecoderOptions::default())
        .map_err(fail)?;

    // One peak per 4096 samples, then squeeze into `buckets`.
    let mut chunk_peaks: Vec<f32> = Vec::new();
    let (mut peak, mut count) = (0f32, 0usize);
    while let Ok(packet) = format.next_packet() {
        if packet.track_id() != track_id {
            continue;
        }
        let Ok(decoded) = decoder.decode(&packet) else { continue };
        let mut buf = SampleBuffer::<f32>::new(decoded.capacity() as u64, *decoded.spec());
        buf.copy_interleaved_ref(decoded);
        for s in buf.samples() {
            peak = peak.max(s.abs());
            count += 1;
            if count == 4096 {
                chunk_peaks.push(peak);
                (peak, count) = (0.0, 0);
            }
        }
    }
    if count > 0 {
        chunk_peaks.push(peak);
    }
    let buckets = buckets.max(1) as usize;
    if chunk_peaks.is_empty() {
        return Ok(vec![0.0; buckets]);
    }
    let per = chunk_peaks.len() as f32 / buckets as f32;
    Ok((0..buckets)
        .map(|i| {
            let start = (i as f32 * per) as usize;
            let end = (((i + 1) as f32 * per) as usize).clamp(start + 1, chunk_peaks.len());
            chunk_peaks[start.min(chunk_peaks.len() - 1)..end]
                .iter()
                .fold(0f32, |a, &b| a.max(b))
                .min(1.0)
        })
        .collect())
}

/// Bar heights (0.0-1.0) for a music visualizer from one buffer of mono samples
/// (a power of two long, e.g. 1024). Low notes on the left.
#[uniffi::export]
pub fn spectrum_bands(samples: Vec<f32>, bands: u32) -> Vec<f32> {
    let n = samples.len();
    let bands = bands.max(1) as usize;
    if n < 2 {
        return vec![0.0; bands];
    }
    let mut planner = realfft::RealFftPlanner::<f32>::new();
    let fft = planner.plan_fft_forward(n);
    // Hann window to avoid smearing.
    let mut input: Vec<f32> = samples
        .iter()
        .enumerate()
        .map(|(i, s)| s * (0.5 - 0.5 * (2.0 * std::f32::consts::PI * i as f32 / n as f32).cos()))
        .collect();
    let mut spectrum = fft.make_output_vec();
    if fft.process(&mut input, &mut spectrum).is_err() {
        return vec![0.0; bands];
    }
    let mags: Vec<f32> = spectrum.iter().map(|c| c.norm() / n as f32).collect();
    // Log-spaced bands, like the ear hears.
    let max_bin = mags.len() as f32;
    (0..bands)
        .map(|b| {
            let lo = max_bin.powf(b as f32 / bands as f32) as usize;
            let hi = (max_bin.powf((b + 1) as f32 / bands as f32) as usize).max(lo + 1).min(mags.len());
            let avg = mags[lo.min(mags.len() - 1)..hi].iter().sum::<f32>() / (hi - lo).max(1) as f32;
            // dB to 0-1 (-60 dB .. 0 dB).
            ((20.0 * (avg + 1e-9).log10() + 60.0) / 60.0).clamp(0.0, 1.0)
        })
        .collect()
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
mod recipe_tests {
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
    fn spectrum_has_band_count() {
        let tone: Vec<f32> = (0..1024).map(|i| (i as f32 * 0.3).sin()).collect();
        let bands = spectrum_bands(tone, 16);
        assert_eq!(bands.len(), 16);
        assert!(bands.iter().all(|b| (0.0..=1.0).contains(b)));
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
