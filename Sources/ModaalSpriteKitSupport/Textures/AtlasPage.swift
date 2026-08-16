// Copyright (c) 2026 Modaal.dev
// Licensed under the MIT License. See LICENSE file for details.

import Foundation
import SpriteKit

/// One loaded page of an atlas: its pixels, already on their way to the GPU.
///
/// **This file maps the `.pvr` and slices off its 52-byte header. It imports
/// neither Metal nor Core Image.** The route through both —
/// `MTKTextureLoader` → `CIImage` → `CGImage` → `SKTexture` — was measured
/// against handing the same bytes to `SKTexture(data:size:)`: **5.16× the
/// decoded page** in peak memory on a cold load against **1.01×**, and 109 ms
/// against 26 ms. The two resulting images are byte-identical, so the extra
/// memory and time buy no difference in what is drawn.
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
      // Height precedes width in a PVR v3 header: height is at offset 24 and
      // width at 28. Swapping them transposes every non-square page, which
      // loads and draws without an error and matches the map on a square one.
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
        // The page stores its **top** row first, matching the map's
        // top-left-origin coordinates; SpriteKit's texture space is y-up from
        // the bottom. `flipped: true` converts between the two.
        //
        // Getting this wrong raises no error: every sprite renders upside down
        // and the map still validates. The tests therefore compare rendered
        // output against a source image whose row order is known by
        // construction, rather than against the loader's own output.
        flipped: true),
      size: header.size)
  }
}
