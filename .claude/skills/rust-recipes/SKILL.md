---
name: rust-recipes
description: Use when an app needs a fast native feature the Rust core (rust/) can do - audio decoding, a waveform seek bar, a music visualizer, colors from artwork, or instant local search - with the Swift and Kotlin calls. Builds on rust-core.
---

# Rust recipes

Tested building blocks for `rust/src/lib.rs` (read rust-core first for how rust/ builds). The full code, with tests, is in `references/recipes.rs`: copy only the recipes the app needs, plus `CoreError`.

All of it compiled, passed Clippy and its tests, and generated bindings, with these versions:

```toml
[dependencies]
thiserror = "2"
symphonia = { version = "0.5", features = ["mp3", "aac", "isomp4"] }   # waveform
realfft = "3"                                                           # visualizer
image = { version = "0.25", default-features = false, features = ["jpeg", "png", "webp"] }  # colors
```
Add only what the copied recipes use (`cargo add ...` in rust/, then commit Cargo.lock). Stay on symphonia 0.5: 0.6 changed its API and the recipe does not build on it.

## Recipes

| Recipe | Rust | Swift | Kotlin |
|---|---|---|---|
| Waveform seek bar | `waveform_peaks(path, buckets)` | `try waveformPeaks(path:buckets:) -> [Float]` | `waveformPeaks(path, buckets.toUInt()): List<Float>` |
| Visualizer bars | `spectrum_bands(samples, bands)` | `spectrumBands(samples:bands:) -> [Float]` | `spectrumBands(samples, bands.toUInt())` |
| Artwork colors | `image_palette(bytes, count)` | `try imagePalette(bytes: Data, count:) -> [Rgb]` | `imagePalette(bytes, count.toUInt()): List<Rgb>` |
| Local search | `SearchIndex` object | `SearchIndex()` / `.add(id:text:)` / `.search(query:limit:)` | `SearchIndex()` / `.add(id, text)` / `.search(query, limit.toUInt())` |

Errors come back as Swift `throws` / a Kotlin exception (`CoreException`). Values are 0.0-1.0, ready to draw.

### Waveform seek bar
- Input: a downloaded audio file (mp3, aac/m4a, flac, wav, ogg). Streams can't be read: download first.
- Call once per file off the main thread, cache the result (it's ~200 floats): Swift `Task.detached`, Kotlin `Dispatchers.Default`.
- Draw: SwiftUI `Canvas` or HStack of capsules, played part in the accent color; tap/drag sets `player.seek`.

### Visualizer
- Needs PCM samples: Swift `AVAudioEngine` + `installTap(onBus:bufferSize: 1024)` on the player node, average channels to mono, call `spectrumBands(samples:bands: 24)`, publish to the UI at ~30 fps.
- A web-view player (audio inside WKWebView/WebView) can't be tapped: do the visualizer only for native playback (downloaded episodes), or skip it.
- Respect Reduce Motion: show a still level meter instead.

### Artwork colors
- Input: image bytes (URLSession / OkHttp download). Use `colors[0]` as background, the first with enough contrast against it as accent (check 4.5:1 for text). Cache by image URL.

### Local search
- Build the index once at launch (or after a refresh) from titles, tracklists, artists; keep the `SearchIndex` alive in a model object.
- Every word must match; whole-word hits rank first. Fine for tens of thousands of short entries. Search as the user types (debounce ~150 ms).

## Rules
- Do networking in Swift/Kotlin (URLSession, OkHttp), not Rust: no TLS libraries needed in rust/, smaller app.
- No `unwrap()` on input that can be bad: return `CoreError` (`panic = "abort"` crashes the app).
- Add a test for every recipe you change; CI runs `cargo test` and Clippy.
