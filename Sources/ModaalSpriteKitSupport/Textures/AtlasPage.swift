// Copyright (c) 2026 Modaal.dev
// Licensed under the MIT License. See LICENSE file for details.

import Foundation
import SpriteKit

/// One loaded page of an atlas: its pixels, already on their way to the GPU.
///
/// **What is deliberately not here: Metal, and Core Image.** The obvious way to
/// read a `.pvr` is `MTKTextureLoader` → `CIImage` → `CGImage` → `SKTexture`,
/// and it is the most expensive thing you can do with these bytes — measured at
/// **5.16× the decoded page** in peak memory on a cold load, against **1.01×**
/// for handing the same bytes straight to `SKTexture(data:size:)`, and 109 ms
/// against 26 ms. The two images are byte-identical. The round-trip buys
/// nothing and costs a duplicate of every page, so this file maps the file and
/// slices off the header.
struct AtlasPage {
  let texture: SKTexture
  let size: AtlasSize

  var width: Int { size.w }
  var height: Int { size.h }
}

/// The PVR v3 container, restricted to the one shape this pipeline ships:
/// uncompressed RGBA8888, 1 surface / 1 face / 1 mip level.
///
/// The header is 52 bytes of little-endian integers, so reading it needs no
/// image framework at all.
enum PVRHeader {

  static let length = 52
  static let magic: UInt32 = 0x0352_5650
  /// `rgba` in the low word, 8/8/8/8 in the high word.
  static let rgba8888Lo: UInt32 = 0x6162_6772
  static let rgba8888Hi: UInt32 = 0x0808_0808
  static let premultipliedFlag: UInt32 = 0x02
  static let colourSpaceSRGB: UInt32 = 1

  struct Fields {
    let size: AtlasSize
    let premultiplied: Bool
    let isSRGB: Bool
    let pixelDataOffset: Int

    var pixelDataLength: Int { size.w * size.h * 4 }
  }

  static func read(_ data: Data, file: String) throws -> Fields {
    guard data.count >= length else {
      throw TextureAtlasError.unsupportedPage(
        file: file, reason: "the file is too small to hold a PVR v3 header")
    }

    func u32(_ offset: Int) -> UInt32 {
      data.withUnsafeBytes { raw in
        raw.loadUnaligned(fromByteOffset: raw.startIndex + offset, as: UInt32.self)
          .littleEndian
      }
    }

    guard u32(0) == magic else {
      throw TextureAtlasError.unsupportedPage(
        file: file, reason: "it is not a PVR v3 container")
    }
    guard u32(8) == rgba8888Lo, u32(12) == rgba8888Hi else {
      throw TextureAtlasError.unsupportedPage(
        file: file,
        reason: "its pixel format is not uncompressed rgba8888")
    }
    guard u32(20) == 0 else {
      throw TextureAtlasError.unsupportedPage(
        file: file, reason: "its channel type is not unsigned-byte-normalised")
    }
    let depth = u32(32), surfaces = u32(36), faces = u32(40), mips = u32(44)
    guard depth == 1, surfaces == 1, faces == 1, mips == 1 else {
      throw TextureAtlasError.unsupportedPage(
        file: file,
        reason: """
          it holds \(surfaces) surface(s), \(faces) face(s), \(mips) mip level(s) \
          and depth \(depth); this loader reads a single flat image
          """)
    }

    return Fields(
      // Height precedes width in a PVR v3 header. Reading them the other way
      // round yields a page that is plausible, differently wrong on every
      // non-square atlas, and silent.
      size: AtlasSize(w: Int(u32(28)), h: Int(u32(24))),
      premultiplied: u32(4) & premultipliedFlag != 0,
      isSRGB: u32(16) == colourSpaceSRGB,
      pixelDataOffset: length + Int(u32(48)))
  }
}

extension AtlasPage {

  /// Map a page file and hand its pixels to SpriteKit.
  ///
  /// - Parameters:
  ///   - url: The `.pvr` on disk.
  ///   - expected: The dimensions the map claims, checked against the header.
  static func load(contentsOf url: URL, expected: AtlasSize) throws -> AtlasPage {
    let file = url.lastPathComponent

    let data: Data
    do {
      // Mapped, not read: the pixels are copied once, into the texture, rather
      // than once into a buffer and again into the texture.
      data = try Data(contentsOf: url, options: .mappedIfSafe)
    } catch {
      throw TextureAtlasError.unreadable(file: file, reason: error.localizedDescription)
    }

    let header = try PVRHeader.read(data, file: file)

    guard header.size == expected else {
      throw TextureAtlasError.pageSizeMismatch(
        file: file, map: expected, page: header.size)
    }
    guard header.premultiplied else {
      throw TextureAtlasError.unsupportedPageColor(
        file: file, reason: "is not premultiplied")
    }
    guard header.isSRGB else {
      throw TextureAtlasError.unsupportedPageColor(
        file: file, reason: "is not tagged sRGB")
    }
    guard data.count >= header.pixelDataOffset + header.pixelDataLength else {
      throw TextureAtlasError.unsupportedPage(
        file: file,
        reason: """
          it is \(data.count) bytes, too short for the \
          \(header.size.w)×\(header.size.h) image its header declares
          """)
    }

    let start = data.startIndex + header.pixelDataOffset
    let pixels = data[start..<(start + header.pixelDataLength)]

    return AtlasPage(
      texture: SKTexture(
        data: pixels,
        size: CGSize(width: header.size.w, height: header.size.h),
        // The page stores its **top** row first, which is what the map's
        // top-left-origin coordinates describe; SpriteKit's texture space is
        // y-up from the bottom. `flipped: true` is what reconciles them.
        //
        // Nothing crashes if this is wrong. Every sprite in the game renders
        // upside down and the map still validates, which is why the tests pin
        // it against a source image whose row order is known by construction
        // rather than checking the loader against itself.
        flipped: true),
      size: header.size)
  }
}
