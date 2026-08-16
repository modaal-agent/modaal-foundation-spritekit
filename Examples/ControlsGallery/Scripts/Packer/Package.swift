// swift-tools-version:5.9

// Copyright (c) 2026 Modaal.dev
// Licensed under the MIT License. See LICENSE file for details.

import PackageDescription

// The packer, pinned. A package of its own, with no targets, so `GalleryMain`
// does not gain a dependency that every checkout would resolve and compile.
// Only `Scripts/pack-atlases.sh` reads this manifest, and only when the artwork
// changes.
//
// `.exact` rather than `.upToNextMajor`, and the reason is not dependency
// hygiene: the packed page is committed, and two packer versions can lay the
// same sprites out differently. A floating version would rewrite 900 KB of
// binary on someone's unrelated re-pack. Raise the version here deliberately,
// and commit the page it produces in that same change.
//
// `Package.resolved` is gitignored repo-wide, so this line is the only pin.
let package = Package(
  name: "Packer",
  dependencies: [
    .package(
      url: "https://github.com/modaal-agent/atlaspack.git", exact: "0.1.1")
  ]
)
