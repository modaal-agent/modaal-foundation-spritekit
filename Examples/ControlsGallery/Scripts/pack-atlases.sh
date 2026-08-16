#!/bin/bash
# Packs Art/Gallery into the atlas the gallery ships, and regenerates the enum
# that names its sprites. Run it whenever a sprite is added, removed or
# redrawn, and commit what it writes:
#
#   Libraries/GalleryMain/Sources/GalleryMain/Atlases/Gallery.1.pvr
#   Libraries/GalleryMain/Sources/GalleryMain/Atlases/Gallery.1.json
#   Libraries/GalleryMain/Sources/GalleryMain/GallerySprite.swift
#
# Those three are committed, so a checkout builds and the tests run with no
# packer present. This script is needed only to *change* the artwork.
#
# The packer is `atlaspack`, taken by URL and pinned in Scripts/Packer's
# manifest. The first run clones and compiles it; later runs rebuild nothing.
# `pack` requires macOS — it decodes the PNGs through ImageIO. `verify` and
# `names` run anywhere.
#
# tile-wood.png is deliberately outside Art/Gallery and outside the atlas. It
# is drawn by `TiledNode`'s shader path, which wraps the sampling coordinate
# across the whole texture, so a tile packed into a shared page would repeat
# its neighbours' pixels. It ships as a loose PNG under
# Sources/GalleryMain/Textures/ and is `GalleryArt`'s one non-atlas texture.
set -euo pipefail

cd "$(dirname "$0")/.."

ATLAS=Gallery
SOURCES="Art/$ATLAS"
TARGET=Libraries/GalleryMain/Sources/GalleryMain
ATLASES="$TARGET/Atlases"
NAMES="$TARGET/GallerySprite.swift"

# Build once and call the binary, rather than `swift run` per subcommand: three
# runs would print three build banners around the output that matters.
swift build --package-path Scripts/Packer --product atlaspack
BIN="$(swift build --package-path Scripts/Packer --show-bin-path)"
ATLASPACK="$BIN/atlaspack"

# `--no-names` because the enum is a source file and --out is a resource
# directory; it is generated separately, into the target's sources.
"$ATLASPACK" pack "$SOURCES" --out "$ATLASES" --name "$ATLAS" --no-names

# `--access internal` overrides a `public` default: the enum names sprites for
# GalleryMain's own pages, and the app target that links the library never
# looks one up.
"$ATLASPACK" names "$ATLASES/$ATLAS.1.json" --out "$NAMES" --access internal

# `pack` already validated what it wrote, so this adds a second to the run. It
# is here because it is also the standalone check: it reads only the committed
# files and the artwork, so it can be run on a checkout that packs nothing.
"$ATLASPACK" verify "$ATLASES" --sources "$SOURCES"
