---
name: rust-core
description: Use when adding or changing Rust code in this app's rust/ folder (the AppCore library called from Swift), adding a Rust crate, or sharing logic with the Android version of the app.
---

# Rust core (rust/ -> AppCore)

`rust/` is a Rust library (`app_core`) linked into the app. UniFFI writes the Swift bindings, so Swift calls Rust like normal Swift. The Android template has the same `rust/` folder; the iPhone and Android versions of one app share logic by copying `rust/` between their repos.

## How it builds (Build IPA workflow, only when rust/Cargo.toml exists)
1. `cargo clippy -- -D warnings` and `cargo test`: a Rust mistake fails here.
2. `cargo rustc --release --target aarch64-apple-ios --crate-type staticlib` -> `libapp_core.a`.
3. `uniffi-bindgen generate --library <that .a> --language swift` -> `Sources/AppCore/AppCore.swift` and `Sources/AppCoreFFI/include/AppCoreFFI.h` (gitignored, never edit or commit them).
4. `Package.swift` adds the `AppCore` and `AppCoreFFI` targets only when those files exist, so builds without Rust still work.

## Adding a function
```rust
#[uniffi::export]
pub fn parse_tracklist(text: String) -> Vec<Track> { ... }

#[derive(uniffi::Record)]
pub struct Track { pub artist: String, pub title: String, pub seconds: u32 }
```
Swift: `import AppCore` then `parseTracklist(text: s)`. snake_case becomes camelCase; every argument is labeled.

- Types: numbers, bool, String, Vec, Option, HashMap, `uniffi::Record` structs, `uniffi::Enum` enums, `uniffi::Object` (Arc-held classes with methods).
- Errors: `#[derive(Debug, thiserror::Error, uniffi::Error)]` enum (`cargo add thiserror` first), return `Result<T, MyError>`; Swift gets `throws`. Never let Rust panic for normal failures: `panic = "abort"` crashes the app.
- Long work: call from a Swift `Task.detached` so the UI doesn't freeze. Async Rust (`async fn` + `#[uniffi::export]`) also works.
- Add a `#[test]` for each new function in `src/lib.rs` (or a `tests` module); CI runs them.

## Adding a crate
- `cargo add <crate>` in `rust/` (or edit Cargo.toml), then commit `Cargo.lock` (CI builds with `--locked`).
- Pure-Rust crates just work. Crates that build C code need `cc` and usually work for aarch64-apple-ios too; crates needing system libraries (OpenSSL etc.) don't: pick a rustls / pure-Rust option.
- If a crate needs an Apple framework, add `.linkedFramework("Name")` to the `AppCoreFFI` target's `linkerSettings` in Package.swift.

## Checking locally (cloud workspace has cargo, no Swift)
```bash
cd rust
cargo clippy --all-targets -- -D warnings && cargo test
cargo build --release --lib
cargo run --bin uniffi-bindgen -- generate --library target/release/libapp_core.a --language swift --no-format --out-dir /tmp/gen
```
Read `/tmp/gen/AppCore.swift` to see the exact Swift names before writing Swift that calls them. The real check is the Actions build going green.

## Keep in mind
- Release profile uses LTO and `panic = "abort"`: small and fast. Keep `strip = "debuginfo"`: uniffi-bindgen reads its metadata from the library's symbols.
- The module names (AppCore / AppCoreFFI, Kotlin package com.hotwheelz3000.core) come from `rust/uniffi.toml`; changing them means changing Package.swift and the workflow too.
- Remove the `print("Rust core: ...")` line in the App struct once the app really calls Rust.
