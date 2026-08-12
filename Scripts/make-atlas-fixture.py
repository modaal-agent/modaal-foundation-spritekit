#!/usr/bin/env python3
# Copyright (c) 2026 Modaal.dev
# Licensed under the MIT License. See LICENSE file for details.
"""Generate the texture-atlas test fixture: source sprites, a page, and maps.

The fixture the loader tests read is checked in, but it is NOT hand-authored —
it comes from here. That matters: the tests assert that a vended sprite node
renders **byte-identical** to its source PNG, and an assertion like that is only
worth anything if the fixture's geometry is something a reader can check. A
committed binary blob would agree with whatever the loader happens to do.

    Scripts/make-atlas-fixture.py Tests/ModaalSpriteKitSupportTests/Fixtures

What it writes:

    Fixtures/Art/Fixture/<name>.png      the "artist's originals"
    Fixtures/Atlases/Fixture.1.pvr       page 1 — RGBA8888, premultiplied, sRGB
    Fixtures/Atlases/Fixture.1.json      page 1's name map
    Fixtures/Atlases/Fixture.2.pvr       page 2 — so multipack is exercised
    Fixtures/Atlases/Fixture.2.json

Deliberate properties, each load-bearing for some test:

* **Every pixel is fully opaque or fully transparent.** Premultiplied and
  straight alpha then agree exactly, so "renders byte-identical to the source"
  can be literal equality rather than a tolerance that would hide a half-pixel
  offset.
* **The pattern is asymmetric in x and y** (red ramps across, green ramps down).
  A transpose, a flip, or a 180° rotation all change the bytes. A checkerboard
  or a solid fill would let the wrong rotation pass.
* **One frame is rotated, one is trimmed, and one is both.** The last is the
  case that actually catches errors: rotation and trim compose, and getting
  either the order or the axis wrong still produces a plausible-looking sprite.
* **Map keys carry a `.png` extension** on some frames and not others, because
  TexturePacker's `trimSpriteNames` is off by default and both forms have to
  normalize to the same name.
* **`flat_alias` shares `flat`'s rect exactly.** Identical rects are legal —
  auto-aliasing collapses duplicate sprites onto one rect under several names —
  while partial overlap is an error.

Standard library only, so it runs on a bare machine with no pip install.
"""

from __future__ import annotations

import json
import struct
import sys
import zlib
from pathlib import Path

# ── The contract's container ────────────────────────────────────────────────
# PVR v3: a 52-byte little-endian header, then the RGBA8888 pixels, top row
# first. Note height precedes width — reversing them yields a plausible page
# that is wrong in exactly the way nothing else catches.
PVR_MAGIC = 0x03525650
PVR_RGBA8888_LO = 0x61626772  # 'rgba'
PVR_RGBA8888_HI = 0x08080808  # 8/8/8/8
PVR_FLAG_PREMULTIPLIED = 0x02
PVR_COLOURSPACE_SRGB = 1

# fourCC 'PVR\3', key 3 (TextureOrientation), 3 bytes: x Right, y Down, z Out.
# `y: Down` is what says the first row in the file is the *top* row, which is
# what makes the map's top-left-origin coordinates describe these pixels.
PVR_ORIENTATION_METADATA = bytes(
    [0x50, 0x56, 0x52, 0x03, 0x03, 0, 0, 0, 0x03, 0, 0, 0, 0x00, 0x01, 0x00]
)


def pvr(pixels: bytes, width: int, height: int) -> bytes:
    """A complete PVR v3 page. Nothing volatile goes in, so two runs match."""
    assert len(pixels) == width * height * 4, "pixel buffer size disagrees with dims"
    header = struct.pack(
        "<13I",
        PVR_MAGIC,
        PVR_FLAG_PREMULTIPLIED,
        PVR_RGBA8888_LO,
        PVR_RGBA8888_HI,
        PVR_COLOURSPACE_SRGB,
        0,  # channel type: UnsignedByteNorm
        height,  # height BEFORE width
        width,
        1,  # depth
        1,  # surfaces
        1,  # faces
        1,  # mip levels
        len(PVR_ORIENTATION_METADATA),
    )
    return header + PVR_ORIENTATION_METADATA + pixels


def png(pixels: bytes, width: int, height: int) -> bytes:
    """A straight-alpha RGBA8 PNG — what an artist's file looks like."""
    raw = b"".join(
        b"\x00" + pixels[row * width * 4 : (row + 1) * width * 4] for row in range(height)
    )

    def chunk(tag: bytes, body: bytes) -> bytes:
        return (
            struct.pack(">I", len(body))
            + tag
            + body
            + struct.pack(">I", zlib.crc32(tag + body) & 0xFFFFFFFF)
        )

    return (
        b"\x89PNG\r\n\x1a\n"
        + chunk(b"IHDR", struct.pack(">IIBBBBB", width, height, 8, 6, 0, 0, 0))
        + chunk(b"IDAT", zlib.compress(raw, 9))
        + chunk(b"IEND", b"")
    )


# ── The fixture's sprites ───────────────────────────────────────────────────


class Sprite:
    """One sprite: what the artist drew, and where it ended up on the page.

    `content_*` is the opaque region inside the authored `source_*` box. For an
    untrimmed sprite they are the same; for a trimmed one the packer kept only
    the content and recorded where it sat.
    """

    def __init__(
        self,
        name: str,
        key: str,
        tint: int,
        source_w: int,
        source_h: int,
        content_x: int,
        content_y: int,
        content_w: int,
        content_h: int,
        sheet_x: int,
        sheet_y: int,
        rotated: bool,
        page: int = 1,
        alias_of: str | None = None,
    ) -> None:
        self.name = name
        self.key = key
        self.tint = tint
        self.source_w, self.source_h = source_w, source_h
        self.content_x, self.content_y = content_x, content_y
        self.content_w, self.content_h = content_w, content_h
        self.sheet_x, self.sheet_y = sheet_x, sheet_y
        self.rotated = rotated
        self.page = page
        self.alias_of = alias_of

    @property
    def trimmed(self) -> bool:
        return (
            self.content_x,
            self.content_y,
            self.content_w,
            self.content_h,
        ) != (0, 0, self.source_w, self.source_h)

    @property
    def sheet_w(self) -> int:
        """Width on the page — the transpose is the whole point of `rotated`."""
        return self.content_h if self.rotated else self.content_w

    @property
    def sheet_h(self) -> int:
        return self.content_w if self.rotated else self.content_h

    def pixel(self, cx: int, cy: int) -> tuple[int, int, int, int]:
        """The colour at content-local (cx, cy), in the artist's orientation.

        Asymmetric in both axes on purpose — see the module docstring.
        """
        return ((cx * 11 + 17) % 256, (cy * 7 + 29) % 256, self.tint, 255)


# Page 1 is 64×64. Rects are disjoint (except the deliberate alias) and every
# sheet rect fits: flat y1–13, spun y15–31 x1–29, padded y15–23 x31–41,
# spun_padded y33–41.
SPRITES = [
    Sprite("flat", "flat.png", 60, 20, 12, 0, 0, 20, 12, 1, 1, rotated=False),
    Sprite("spun", "spun", 97, 16, 28, 0, 0, 16, 28, 1, 15, rotated=True),
    Sprite("padded", "padded.png", 134, 24, 24, 7, 5, 10, 8, 31, 15, rotated=False),
    Sprite(
        "spun_padded", "spun_padded.png", 171, 18, 26, 4, 6, 8, 14, 1, 33, rotated=True
    ),
    # Same rect as `flat`, under a second name. Legal; partial overlap is not.
    Sprite(
        "flat_alias", "flat_alias.png", 60, 20, 12, 0, 0, 20, 12, 1, 1, rotated=False,
        alias_of="flat",
    ),
    # Page 2 exists so multipack is exercised by something other than a comment.
    Sprite("second_page", "second_page.png", 208, 12, 10, 0, 0, 12, 10, 2, 3,
           rotated=False, page=2),
]

PAGES = {1: (64, 64), 2: (16, 16)}


def build_page(page: int, width: int, height: int) -> bytes:
    """Compose the page, placing each sprite's content at its sheet rect."""
    buf = bytearray(width * height * 4)  # transparent, and premultiplied-clean
    for sprite in SPRITES:
        if sprite.page != page or sprite.alias_of is not None:
            continue
        for cy in range(sprite.content_h):
            for cx in range(sprite.content_w):
                if sprite.rotated:
                    # Recovery is counter-clockwise (+π/2), so the packer's own
                    # placement is the clockwise turn: source (cx, cy) lands at
                    # sheet (h - 1 - cy, cx) within the sheet rect.
                    sx = sprite.sheet_x + (sprite.content_h - 1 - cy)
                    sy = sprite.sheet_y + cx
                else:
                    sx = sprite.sheet_x + cx
                    sy = sprite.sheet_y + cy
                offset = (sy * width + sx) * 4
                buf[offset : offset + 4] = bytes(sprite.pixel(cx, cy))
    return bytes(buf)


def build_source_png(sprite: Sprite) -> bytes:
    """The artist's file: the authored box, with the content where it belongs."""
    buf = bytearray(sprite.source_w * sprite.source_h * 4)
    for cy in range(sprite.content_h):
        for cx in range(sprite.content_w):
            x, y = sprite.content_x + cx, sprite.content_y + cy
            offset = (y * sprite.source_w + x) * 4
            buf[offset : offset + 4] = bytes(sprite.pixel(cx, cy))
    return png(bytes(buf), sprite.source_w, sprite.source_h)


def build_map(page: int, width: int, height: int) -> dict:
    frames = {}
    for sprite in SPRITES:
        if sprite.page != page:
            continue
        frames[sprite.key] = {
            # `frame` is in SOURCE orientation even when rotated — the sheet
            # rect is this transposed. Writing the sheet dims here is the
            # single most common way to get this format wrong.
            "frame": {
                "x": sprite.sheet_x,
                "y": sprite.sheet_y,
                "w": sprite.content_w,
                "h": sprite.content_h,
            },
            "rotated": sprite.rotated,
            "trimmed": sprite.trimmed,
            "spriteSourceSize": {
                "x": sprite.content_x,
                "y": sprite.content_y,
                "w": sprite.content_w,
                "h": sprite.content_h,
            },
            "sourceSize": {"w": sprite.source_w, "h": sprite.source_h},
        }
    return {
        "frames": dict(sorted(frames.items())),
        "meta": {
            "app": "make-atlas-fixture.py",
            "version": "1.0",
            "image": f"Fixture.{page}.pvr",
            "format": "RGBA8888",
            "size": {"w": width, "h": height},
            "scale": "1",
            "modaal": {
                "atlas": "Fixture",
                "page": page,
                "premultiplied": True,
                "colorSpace": "sRGB",
            },
        },
    }


def main() -> int:
    if len(sys.argv) != 2:
        print(__doc__)
        return 2
    root = Path(sys.argv[1])
    art = root / "Art" / "Fixture"
    atlases = root / "Atlases"
    art.mkdir(parents=True, exist_ok=True)
    atlases.mkdir(parents=True, exist_ok=True)

    for sprite in SPRITES:
        (art / f"{sprite.name}.png").write_bytes(build_source_png(sprite))
        print(f"  {sprite.name}.png  {sprite.source_w}×{sprite.source_h}")

    for page, (width, height) in PAGES.items():
        (atlases / f"Fixture.{page}.pvr").write_bytes(
            pvr(build_page(page, width, height), width, height)
        )
        (atlases / f"Fixture.{page}.json").write_text(
            json.dumps(build_map(page, width, height), indent=2, sort_keys=False) + "\n"
        )
        print(f"  Fixture.{page}.pvr/.json  {width}×{height}")

    return 0


if __name__ == "__main__":
    raise SystemExit(main())
