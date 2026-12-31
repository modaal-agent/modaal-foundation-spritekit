// Copyright (c) 2026 Modaal.dev
// Licensed under the MIT License. See LICENSE file for details.

import Foundation
import SpriteKit

/// One loaded page of an atlas: its pixels, already on their way to the GPU.
///
/// **The page's pixels go to `SKTexture(data:size:)`, and neither Metal nor Core
/// Image is imported.** The route through both — `MTKTextureLoader` → `CIImage`
/// → `CGImage` → `SKTexture` — was measured with a plain page against handing
/// over the same bytes: **5.16× the decoded page** in peak memory on a cold load
/// against **1.01×**, and 109 ms against 26 ms. The two resulting images are
/// byte-identical, so the extra memory and time buy no difference in what is
/// drawn. A packed page is unpacked first, which takes its size a second time
/// for the moment in which SpriteKit copies it.
struct AtlasPage {
  let texture: SKTexture
  let size: AtlasSize

  var width: Int { size.w }
  var height: Int { size.h }
}

/// The PVR v3 container, restricted to the shape this pipeline ships: 1 surface /
/// 1 face / 1 mip level, with pixels in one of two formats.
///
/// The header is 52 bytes of little-endian integers, so reading it needs no
/// image framework at all.
enum PVRHeader {

  static let length = 52
  static let magic: UInt32 = 0x0352_5650
  static let premultipliedFlag: UInt32 = 0x02
  static let colourSpaceSRGB: UInt32 = 1

  /// What the pixels are, by the number that a PVR v3 header has for it.
  enum PixelFormat: UInt64 {
    /// `rgba` in the low word, 8/8/8/8 in the high word.
    case rgba8888 = 0x0808_0808_6162_6772
    /// A block of 16 bytes for every 4×4 pixels.
    case astc4x4 = 27
  }

  struct Fields {
    let size: AtlasSize
    let format: PixelFormat
    let premultiplied: Bool
    let isSRGB: Bool
    let pixelDataOffset: Int

    /// The bytes of the pixels as the page stores them, unpacked.
    var pixelDataLength: Int {
      switch format {
      case .rgba8888: return size.w * size.h * 4
      case .astc4x4: return ((size.w + 3) / 4) * ((size.h + 3) / 4) * 16
      }
    }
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
    guard let format = PixelFormat(rawValue: UInt64(u32(12)) << 32 | UInt64(u32(8))) else {
      throw TextureAtlasError.unsupportedPage(
        file: file,
        reason: "its pixels are neither RGBA8888 nor ASTC 4×4 blocks")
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
      format: format,
      premultiplied: u32(4) & premultipliedFlag != 0,
      isSRGB: u32(16) == colourSpaceSRGB,
      pixelDataOffset: length + Int(u32(48)))
  }
}

extension AtlasPage {

  /// Map a page file and hand its pixels to SpriteKit.
  ///
  /// - Parameters:
  ///   - url: The `.pvr` or `.pvr.lzfse` on disk.
  ///   - expected: The dimensions the map claims, checked against the header.
  static func load(contentsOf url: URL, expected: AtlasSize) throws -> AtlasPage {
    let file = url.lastPathComponent

    let data: Data
    do {
      // Mapped, not read: the pixels of a plain page are copied once, into the
      // texture, rather than once into a buffer and again into the texture.
      data = try Data(contentsOf: url, options: .mappedIfSafe)
    } catch {
      throw TextureAtlasError.unreadable(file: file, reason: error.localizedDescription)
    }

    let page = try AtlasPageFile(data, file: file)
    let header = page.header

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

    // SpriteKit copies the pixels, and lets go of the data it was given only when
    // the autorelease pool drains. The pool here returns the memory of an unpacked
    // page before the next page takes its own; without it, an atlas would hold
    // all of its pages twice until the caller's pool drains.
    let texture = try autoreleasepool {
      SKTexture(
        data: try page.pixels(),
        size: CGSize(width: header.size.w, height: header.size.h),
        // The page stores its **top** row first, matching the map's
        // top-left-origin coordinates; SpriteKit's texture space is y-up from
        // the bottom. `flipped: true` converts between the two.
        //
        // Getting this wrong raises no error: every sprite renders upside down
        // and the map still validates. The tests therefore compare rendered
        // output against a source image whose row order is known by
        // construction, rather than against the loader's own output.
        flipped: true)
    }
    return AtlasPage(texture: texture, size: header.size)
  }
}
