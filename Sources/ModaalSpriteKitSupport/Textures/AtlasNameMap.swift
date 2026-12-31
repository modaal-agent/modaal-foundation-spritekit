// Copyright (c) 2026 Modaal.dev
// Licensed under the MIT License. See LICENSE file for details.

import Foundation

/// A rectangle in page pixels, **top-left origin** — the packer's coordinate
/// system, not SpriteKit's. The flip to SpriteKit's bottom-left y-up axis
/// happens once, in `LoadedTextureAtlas`, and nowhere else.
public struct AtlasRect: Equatable, Sendable {
  public var x: Int
  public var y: Int
  public var w: Int
  public var h: Int

  public init(x: Int, y: Int, w: Int, h: Int) {
    self.x = x
    self.y = y
    self.w = w
    self.h = h
  }
}

/// Pixel dimensions.
public struct AtlasSize: Equatable, Sendable {
  public var w: Int
  public var h: Int

  public init(w: Int, h: Int) {
    self.w = w
    self.h = h
  }
}

/// One sprite's entry in a page's name map.
public struct AtlasFrame: Equatable, Sendable {

  /// The sprite's name, normalized to extensionless.
  public let name: String

  /// Which page of the atlas holds it, numbered from 1.
  public let page: Int

  /// The packed rect **in source orientation**.
  ///
  /// For a rotated sprite this is *not* where the pixels are — see `sheetRect`.
  public let frame: AtlasRect

  /// Whether the packer turned the sprite 90° to make it fit.
  public let rotated: Bool

  /// Whether the packer dropped a transparent margin the artist drew.
  public let trimmed: Bool

  /// The kept content's offset and extent within the authored image.
  ///
  /// Equal to `(0, 0, sourceSize)` when the sprite is not trimmed.
  public let spriteSourceSize: AtlasRect

  /// The size the artist drew, margin included. This is the sprite's logical
  /// size — what a caller lays out against — regardless of how it was packed.
  public let sourceSize: AtlasSize

  /// **The rect the sprite actually occupies on the page.**
  ///
  /// For a rotated frame the packed rect is the frame *transposed*: `frame.w`
  /// and `frame.h` stay in source orientation, so the pixels span `frame.h`
  /// across and `frame.w` down.
  ///
  /// Every bounds, overlap and sub-texture computation goes through this one
  /// property. Using `frame` directly for a rotated sprite reports overlaps and
  /// out-of-bounds rects for a valid map: on a 136-sprite export it produced 17
  /// false overlaps and 2 false out-of-bounds, which read as a broken export
  /// rather than a reader bug.
  public var sheetRect: AtlasRect {
    rotated
      ? AtlasRect(x: frame.x, y: frame.y, w: frame.h, h: frame.w)
      : frame
  }

  /// Whether the cheap `texture(named:)` path can serve this sprite.
  ///
  /// A rotated or trimmed sprite cannot be expressed as a plain `SKTexture` —
  /// `SKTexture(rect:in:)` slices axis-aligned rects and has no rotated
  /// variant — so those sprites are served only by `spriteNode(for:)`.
  public var isFlat: Bool { !rotated && !trimmed }
}

/// One page's name map: the `<Atlas>.<n>.json` sitting beside the page,
/// `<Atlas>.<n>.pvr.lzfse` or `<Atlas>.<n>.pvr`.
///
/// A subset of the TexturePacker JSON (hash) format, which free-tex-packer and
/// Aseprite also emit, plus a `meta.modaal` object recording what the page's
/// bytes actually are.
public struct AtlasNameMap: Equatable, Sendable {

  /// The page's dimensions as the map reports them. Checked against the page
  /// file's own header at load — a map that disagrees with its page places
  /// every sprite slightly wrong, and nothing else notices.
  public let size: AtlasSize

  /// The page file this map describes, e.g. `Sprites.1.pvr.lzfse`.
  public let image: String

  /// Whether the page's colour channels are premultiplied by alpha.
  public let premultiplied: Bool

  /// The page's colour space, e.g. `sRGB`.
  public let colorSpace: String

  /// Frames by normalized name.
  public let frames: [String: AtlasFrame]

  // MARK: - Decoding

  /// Parse one page's map.
  ///
  /// - Parameters:
  ///   - data: The `.json` file's bytes.
  ///   - page: The page number this map is for, taken from the filename.
  ///   - file: The filename, used only to name the file in errors.
  ///
  /// Each check here rejects a map that would otherwise put wrong pixels on
  /// screen. Wider schema checking — unknown keys, digest freshness, page
  /// budgets — belongs to the packer's `verify` step, which runs at author time
  /// and reports to a person who can re-export. Running those checks here would
  /// spend launch time reaching the same verdict CI already has.
  public static func decode(_ data: Data, page: Int, file: String) throws -> AtlasNameMap {
    let raw: RawMap
    do {
      raw = try JSONDecoder().decode(RawMap.self, from: data)
    } catch {
      throw TextureAtlasError.malformedMap(file: file, reason: String(describing: error))
    }

    guard let modaal = raw.meta.modaal else {
      throw TextureAtlasError.malformedMap(
        file: file,
        reason: """
          no 'meta.modaal' object, so there is no record of whether the page is \
          premultiplied. Run this map through `atlaspack convert` — a \
          straight-alpha page loaded as premultiplied renders with dark fringes \
          around every sprite, which is easy to mistake for the artwork.
          """)
    }

    var frames: [String: AtlasFrame] = [:]
    for (rawName, rawFrame) in raw.frames {
      let name = Self.normalized(rawName)

      // Two names that normalize to the same key would silently shadow each
      // other, and which one won would depend on dictionary order.
      if frames[name] != nil {
        throw TextureAtlasError.duplicateName(name, file: file)
      }

      // `pivot` has to be checked rather than ignored. Enabling "write pivot
      // points" in a packer stamps it on *every* frame, and a non-default value
      // that gets dropped moves the sprite by up to its own width and height,
      // on a map that passes every other check.
      if let pivot = rawFrame.pivot, !Self.isDefaultPivot(pivot) {
        throw TextureAtlasError.unsupportedPivot(sprite: name, file: file)
      }

      frames[name] = AtlasFrame(
        name: name,
        page: page,
        frame: rawFrame.frame.rect,
        rotated: rawFrame.rotated,
        trimmed: rawFrame.trimmed,
        spriteSourceSize: rawFrame.spriteSourceSize.rect,
        sourceSize: AtlasSize(w: rawFrame.sourceSize.w, h: rawFrame.sourceSize.h))
    }

    return AtlasNameMap(
      size: AtlasSize(w: raw.meta.size.w, h: raw.meta.size.h),
      image: raw.meta.image,
      premultiplied: modaal.premultiplied,
      colorSpace: modaal.colorSpace,
      frames: frames)
  }

  /// Strip a single trailing image extension.
  ///
  /// Both forms are accepted because TexturePacker's `trimSpriteNames` is
  /// **off** by default: requiring extensionless names would reject the
  /// recommended tool's own unmodified output. Extensionless is what the
  /// generated enum uses, so that is what everything normalizes to.
  static func normalized(_ rawName: String) -> String {
    let known: Set<String> = ["png", "jpg", "jpeg", "tga", "bmp", "gif", "webp"]
    guard let dot = rawName.lastIndex(of: "."),
      known.contains(rawName[rawName.index(after: dot)...].lowercased())
    else {
      return rawName
    }
    return String(rawName[rawName.startIndex..<dot])
  }

  /// `(0.5, 0.5)` — the centre, and `SKSpriteNode`'s own default anchor.
  ///
  /// Any other pivot throws `unsupportedPivot` with the sprite's name rather
  /// than being applied. Producers disagree on whether pivot y is measured from
  /// the top or the bottom of the frame, both readings decode without error,
  /// and applying a pivot changes only the anchor point — so a sprite honoured
  /// under the wrong reading is drawn offset with nothing to indicate which
  /// reading was used. Throwing names the sprite and the file instead.
  private static func isDefaultPivot(_ pivot: RawPivot) -> Bool {
    abs(pivot.x - 0.5) < 0.0001 && abs(pivot.y - 0.5) < 0.0001
  }
}

// MARK: - Wire format

/// The JSON shapes, kept private so the decoded `AtlasFrame` is the only thing
/// the rest of the package sees.
///
/// Unknown keys — `meta.smartupdate`, a producer's own extras — are ignored by
/// `Decodable` rather than rejected, so an unmodified export from any of the
/// supported packers decodes without being edited first.
private struct RawMap: Decodable {
  let frames: [String: RawFrame]
  let meta: RawMeta
}

private struct RawFrame: Decodable {
  let frame: RawRect
  let rotated: Bool
  let trimmed: Bool
  let spriteSourceSize: RawRect
  let sourceSize: RawSize
  let pivot: RawPivot?
}

private struct RawRect: Decodable {
  let x: Int
  let y: Int
  let w: Int
  let h: Int

  var rect: AtlasRect { AtlasRect(x: x, y: y, w: w, h: h) }
}

private struct RawSize: Decodable {
  let w: Int
  let h: Int
}

private struct RawPivot: Decodable {
  let x: Double
  let y: Double
}

private struct RawMeta: Decodable {
  let image: String
  let size: RawSize
  let modaal: RawModaal?
}

private struct RawModaal: Decodable {
  let premultiplied: Bool
  let colorSpace: String
}
