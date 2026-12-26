// swift-tools-version:5.9

// Copyright (c) 2026 Modaal.dev
// Licensed under the MIT License. See LICENSE file for details.

import PackageDescription

// Complete concurrency checking as warnings, under the Swift 5 language mode.
//
// The Swift 6 language mode turns the same diagnostics into errors, which means
// adopting it in one commit or not at all. Complete checking reports the whole
// surface at once and lets the count come down release by release, so it is on
// from the first commit rather than added once the code has grown under no
// checking at all. CI does not fail on these warnings; when the count reaches
// zero it starts to.
//
// What a consumer sees is unaffected either way: language mode is a property of
// the package being compiled, not something that propagates through `import`. A
// Swift 6 consumer reads this package's `Sendable` and isolation annotations,
// and those are what this setting exists to get right.
let strictConcurrency: [SwiftSetting] = [
  .enableExperimentalFeature("StrictConcurrency")
]

// iOS only: every module imports SpriteKit and UIKit. There is no watchOS lane
// here, unlike modaal-foundation-core.
let package = Package(
  name: "ModaalFoundationSpriteKit",
  platforms: [
    .iOS(.v16)
  ],
  products: [
    .library(name: "ModaalSpriteKitUtils", targets: ["ModaalSpriteKitUtils"]),
    .library(name: "ModaalSpriteKitSupport", targets: ["ModaalSpriteKitSupport"]),
    .library(name: "ModaalSpriteKitRIBs", targets: ["ModaalSpriteKitRIBs"]),
  ],
  dependencies: [
    // `.upToNextMinor`, not `from:`, while core is on a 0.x line: SwiftPM reads
    // `from: "0.1.0"` as `0.1.0 ..< 1.0.0`, which would accept a breaking core
    // 0.2.0 without an edit here. See CONTRIBUTING.md, "Releases".
    .package(
      url: "https://github.com/modaal-agent/modaal-foundation-core.git",
      .upToNextMinor(from: "0.1.0")),
    .package(url: "https://github.com/modaal-agent/CombineRIBs.git", from: "2.2.0"),
    .package(url: "https://github.com/Quick/Nimble.git", from: "14.0.0"),
    .package(url: "https://github.com/Quick/Quick.git", from: "7.6.2"),
  ],
  targets: [
    // MARK: - ModaalSpriteKitUtils

    // No package dependencies, deliberately: system frameworks only (SpriteKit,
    // CoreGraphics, UIKit), so a project that wants the geometry and timing
    // helpers resolves nothing else to get them.
    .target(
      name: "ModaalSpriteKitUtils",
      swiftSettings: strictConcurrency
    ),
    .testTarget(
      name: "ModaalSpriteKitUtilsTests",
      dependencies: [
        .target(name: "ModaalSpriteKitUtils"),
        .product(name: "Nimble", package: "Nimble"),
        .product(name: "Quick", package: "Quick"),
      ],
      swiftSettings: strictConcurrency
    ),

    // MARK: - ModaalSpriteKitSupport

    .target(
      name: "ModaalSpriteKitSupport",
      dependencies: [
        .target(name: "ModaalSpriteKitUtils"),
        .product(name: "ModaalCombine", package: "modaal-foundation-core"),
      ],
      swiftSettings: strictConcurrency
    ),
    .testTarget(
      name: "ModaalSpriteKitSupportTests",
      dependencies: [
        .target(name: "ModaalSpriteKitSupport"),
        // Imported directly by the atlas specs; declared rather than inherited
        // through ModaalSpriteKitSupport.
        .target(name: "ModaalSpriteKitUtils"),
        .product(name: "Nimble", package: "Nimble"),
        .product(name: "Quick", package: "Quick"),
      ],
      resources: [
        // `.copy`, not `.process`: the atlas loader looks pages up by name in a
        // subdirectory, and `.process` flattens the tree. It would also try to
        // "optimize" the fixture PNGs, and the tests compare those byte for
        // byte against what the loader renders.
        .copy("Fixtures")
      ],
      swiftSettings: strictConcurrency
    ),

    // MARK: - ModaalSpriteKitRIBs

    .target(
      name: "ModaalSpriteKitRIBs",
      dependencies: [
        .target(name: "ModaalSpriteKitUtils"),
        .product(name: "CombineRIBs", package: "CombineRIBs"),
      ],
      swiftSettings: strictConcurrency
    ),
    .testTarget(
      name: "ModaalSpriteKitRIBsTests",
      dependencies: [
        .target(name: "ModaalSpriteKitRIBs"),
        // Imported directly by the navigator's specs.
        .target(name: "ModaalSpriteKitUtils"),
        .product(name: "Nimble", package: "Nimble"),
        .product(name: "Quick", package: "Quick"),
      ],
      swiftSettings: strictConcurrency
    ),
  ]
)
