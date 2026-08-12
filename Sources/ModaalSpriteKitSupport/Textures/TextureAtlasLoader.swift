// Copyright (c) 2026 Modaal.dev
// Licensed under the MIT License. See LICENSE file for details.

import Foundation
import SpriteKit

/// Loads sprite atlases from any bundle, in the committed page + name-map
/// format that `atlaspack` produces and validates.
///
/// An atlas is an ordered set of `(page, map)` pairs — `<Name>.1.pvr` with
/// `<Name>.1.json`, then `.2`, and so on — discovered by counting up from 1
/// until a page is missing. Multiple pages exist because a packer splits an
/// atlas that outgrows one page, and a loader that handled only the first would
/// lose the rest silently.
public struct TextureAtlasLoader: TextureAtlasLoading, Sendable {

  public init() {}

  public func loadAtlas(_ descriptor: AtlasDescriptor) throws -> LoadedAtlas {
    let mapURLs = Self.pageMapURLs(for: descriptor)
    guard !mapURLs.isEmpty else {
      throw TextureAtlasError.atlasNotFound(
        name: descriptor.name,
        bundle: descriptor.bundle.bundleURL.lastPathComponent)
    }

    var pages: [AtlasPage] = []
    var frames: [String: AtlasFrame] = [:]

    for (index, mapURL) in mapURLs.enumerated() {
      let page = index + 1
      let mapFile = mapURL.lastPathComponent

      let data: Data
      do {
        data = try Data(contentsOf: mapURL)
      } catch {
        throw TextureAtlasError.unreadable(
          file: mapFile, reason: error.localizedDescription)
      }

      let map = try AtlasNameMap.decode(data, page: page, file: mapFile)
      let pageURL = mapURL.deletingLastPathComponent()
        .appendingPathComponent(map.image)
      let loaded = try AtlasPage.load(contentsOf: pageURL, expected: map.size)

      // `meta.modaal` describes what the packer wrote; the header describes
      // what is actually in the file. They are checked against each other
      // because a page converted with the wrong flags loads without complaint
      // and renders with dark fringes that look like an artwork problem.
      guard map.premultiplied else {
        throw TextureAtlasError.unsupportedPageColor(
          file: mapFile, reason: "is recorded as straight (non-premultiplied) alpha")
      }
      guard map.colorSpace.caseInsensitiveCompare("sRGB") == .orderedSame else {
        throw TextureAtlasError.unsupportedPageColor(
          file: mapFile, reason: "is recorded as '\(map.colorSpace)', not sRGB")
      }

      for (name, frame) in map.frames {
        // Names are unique across the whole atlas, not per page: a sprite that
        // appears on two pages would resolve to whichever page loaded last.
        if let existing = frames[name] {
          throw TextureAtlasError.duplicateName(
            name, file: "\(descriptor.name).\(existing.page)/\(page)")
        }
        let rect = frame.sheetRect
        guard rect.x >= 0, rect.y >= 0,
          rect.x + rect.w <= map.size.w, rect.y + rect.h <= map.size.h
        else {
          throw TextureAtlasError.frameOutOfBounds(
            sprite: name, file: mapFile, rect: rect, page: map.size)
        }
        frames[name] = frame
      }

      pages.append(loaded)
    }

    return LoadedTextureAtlas(name: descriptor.name, pages: pages, frames: frames)
  }

  /// Every `<Name>.<n>.json` present in the bundle, in page order.
  ///
  /// Stops at the first gap rather than scanning the bundle: a missing page 2
  /// with a page 3 present is a broken export, and quietly loading 1 and 3
  /// would turn it into a handful of missing sprites instead of an error.
  private static func pageMapURLs(for descriptor: AtlasDescriptor) -> [URL] {
    var urls: [URL] = []
    var page = 1
    while let url = descriptor.bundle.url(
      forResource: "\(descriptor.name).\(page)",
      withExtension: "json",
      subdirectory: descriptor.subdirectory)
    {
      urls.append(url)
      page += 1
    }
    return urls
  }
}

/// The loaded table. Immutable once built.
///
/// `@unchecked` because `SKTexture` carries no `Sendable` conformance. What is
/// being claimed is narrow and true: every stored property is a `let` assigned
/// during `init`, and the textures are read-only handles from there on. What is
/// **not** claimed is that the nodes this vends may be used from anywhere —
/// building an `SKNode` off-main is fine, attaching one to a running scene is
/// not, and that is the caller's business as it is with any other node.
final class LoadedTextureAtlas: LoadedAtlas, @unchecked Sendable {

  let name: String
  let textureNames: Set<String>
  var pageTextures: [SKTexture] { pages.map(\.texture) }

  init(name: String, pages: [AtlasPage], frames: [String: AtlasFrame]) {
    self.name = name
    self.pages = pages
    self.frames = frames
    self.textureNames = Set(frames.keys)
  }

  func frame(for name: String) -> AtlasFrame? {
    frames[AtlasNameMap.normalized(name)]
  }

  func texture(named name: String) -> SKTexture? {
    guard let frame = frame(for: name), frame.isFlat else { return nil }
    return subTexture(for: frame)
  }

  func spriteNode(for name: String) -> AtlasSpriteNode? {
    guard let frame = frame(for: name) else { return nil }

    let sheet = frame.sheetRect
    let image = SKSpriteNode(texture: subTexture(for: frame))

    // The child is sized to the SHEET rect — its own pixels. Sizing it to the
    // source dimensions instead would *stretch* a rotated sprite into the right
    // bounding box rather than turning it, which looks nearly right at a
    // glance and is wrong everywhere.
    image.size = CGSize(width: sheet.w, height: sheet.h)

    if frame.rotated {
      // Recovery is counter-clockwise. The wrong direction is not obviously
      // wrong to look at — on a near-uniform sprite the two differ by very
      // little — so this is pinned by a pixel comparison in the tests, not by
      // eye.
      image.zRotation = .pi / 2
    }

    if frame.trimmed {
      // Put the kept content back where the artist drew it, inside the
      // untrimmed box, converting the map's top-left origin to SpriteKit's
      // y-up. With the default (0.5, 0.5) anchor both boxes are centred, so
      // this is the offset between their centres.
      let source = frame.sourceSize
      let content = frame.spriteSourceSize
      image.position = CGPoint(
        x: CGFloat(content.x) + CGFloat(content.w) / 2 - CGFloat(source.w) / 2,
        y: CGFloat(source.h) / 2 - (CGFloat(content.y) + CGFloat(content.h) / 2))
    }

    return AtlasSpriteNode(
      spriteName: frame.name,
      logicalSize: CGSize(width: frame.sourceSize.w, height: frame.sourceSize.h),
      imageNode: image)
  }

  // MARK: - Private

  private let pages: [AtlasPage]
  private let frames: [String: AtlasFrame]

  /// The sprite's pixels as a sub-rect of its page.
  ///
  /// `SKTexture(rect:in:)` takes **normalized, bottom-left-origin** coordinates
  /// and the map is in top-left pixels, so this is where the y-flip happens.
  /// Sub-textures share the page's memory — that is the entire point of an
  /// atlas — so this is cheap enough to do per call.
  private func subTexture(for frame: AtlasFrame) -> SKTexture {
    let page = pages[frame.page - 1]
    let sheet = frame.sheetRect
    let rect = CGRect(
      x: CGFloat(sheet.x) / CGFloat(page.width),
      y: CGFloat(page.height - sheet.y - sheet.h) / CGFloat(page.height),
      width: CGFloat(sheet.w) / CGFloat(page.width),
      height: CGFloat(sheet.h) / CGFloat(page.height))
    return SKTexture(rect: rect, in: page.texture)
  }
}
