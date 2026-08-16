// swift-tools-version:5.9

// Copyright (c) 2026 Modaal.dev
// Licensed under the MIT License. See LICENSE file for details.

import PackageDescription

// Same setting as the framework targets: complete concurrency checking as
// warnings under the Swift 5 language mode. See the root Package.swift for the
// full rationale.
let strictConcurrency: [SwiftSetting] = [
  .enableExperimentalFeature("StrictConcurrency")
]

let package = Package(
  name: "GalleryMain",
  platforms: [
    .iOS(.v16)
  ],
  products: [
    .library(name: "GalleryMain", targets: ["GalleryMain"])
  ],
  dependencies: [
    // The framework this gallery demonstrates, by relative path: the gallery
    // always builds against the working tree, so a page can demo a control
    // before it is tagged, and there is no version pin to maintain.
    .package(path: "../../../.."),
    .package(url: "https://github.com/Quick/Nimble.git", from: "14.0.0"),
    .package(url: "https://github.com/Quick/Quick.git", from: "7.6.2"),
  ],
  targets: [
    .target(
      name: "GalleryMain",
      dependencies: [
        .product(name: "ModaalSpriteKitSupport", package: "modaal-foundation-spritekit"),
        .product(name: "ModaalSpriteKitUtils", package: "modaal-foundation-spritekit"),
      ],
      resources: [
        // `.copy`, not `.process`: `AtlasDescriptor` looks the page and its
        // map up by name in a subdirectory, and `.process` flattens the tree.
        //
        // The directory sits inside the target rather than beside the app
        // because SwiftPM resources must live under the target's own
        // directory, and the screenshot tests load the atlas with no app
        // running. The *source* PNGs it is packed from are not here at all:
        // they live in Examples/ControlsGallery/Art/Gallery, outside every
        // build tree, and `Scripts/pack-atlases.sh` turns them into these.
        .copy("Atlases"),
        // `.copy` for the same reason: `GallerySound` resolves each file in
        // the `Sounds` subdirectory, which `.process` would flatten away.
        // These are authored files, not generated ones — there is no packing
        // step for audio.
        .copy("Sounds"),
      ],
      swiftSettings: strictConcurrency
    ),
    .testTarget(
      name: "GalleryMainTests",
      dependencies: [
        .target(name: "GalleryMain"),
        // Imported directly by the navigation specs, which inspect the
        // `Button` nodes Home builds; declared rather than inherited.
        .product(name: "ModaalSpriteKitSupport", package: "modaal-foundation-spritekit"),
        .product(name: "Nimble", package: "Nimble"),
        .product(name: "Quick", package: "Quick"),
      ],
      swiftSettings: strictConcurrency
    ),
  ]
)
