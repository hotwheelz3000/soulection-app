// swift-tools-version: 6.0

import Foundation
import PackageDescription

// Rust core (rust/): show colors and the Songs search. The Build IPA workflow compiles it
// for iPhone and writes its Swift bindings to Sources/AppCore and Sources/AppCoreFFI before
// building. Without those files the app still builds (no show colors; simpler search).
let packageDir = Context.packageDirectory
let rustLibDir = packageDir + "/rust/target/aarch64-apple-ios/release"
let hasRust = FileManager.default.fileExists(atPath: packageDir + "/rust/Cargo.toml")
    && FileManager.default.fileExists(atPath: packageDir + "/Sources/AppCore/AppCore.swift")

let rustTargets: [Target] = hasRust ? [
    .target(
        name: "AppCoreFFI",
        path: "Sources/AppCoreFFI",
        linkerSettings: [
            .unsafeFlags(["-L", rustLibDir]),
            .linkedLibrary("app_core"),
        ]
    ),
    .target(
        name: "AppCore",
        dependencies: ["AppCoreFFI"],
        path: "Sources/AppCore",
        // Generated code; Swift 5 mode keeps strict concurrency checks off it.
        swiftSettings: [.swiftLanguageMode(.v5)]
    ),
] : []

let package = Package(
    name: "SoulectionRadio",
    platforms: [
        .iOS(.v17),
    ],
    products: [
        // The main app (named by `product:` in xtool.yml).
        .library(
            name: "SoulectionRadio",
            targets: ["SoulectionRadio"]
        ),
        // The Now Playing widget (an app extension, listed under `extensions:` in xtool.yml).
        .library(
            name: "SoulectionWidget",
            targets: ["SoulectionWidget"]
        ),
    ],
    targets: rustTargets + [
        .target(
            name: "SoulectionRadio",
            dependencies: hasRust ? ["AppCore"] : []
        ),
        .target(name: "SoulectionWidget"),
    ]
)
