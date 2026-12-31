// Copyright (c) 2026 Modaal.dev
// Licensed under the MIT License. See LICENSE file for details.

import Foundation

/// Why an atlas could not be loaded.
///
/// Every case names the file, the sprite, or the setting at fault, and its
/// `description` says which of them to change. The reader is whoever is looking
/// at a screen of missing artwork, often just after re-exporting it, so a
/// message of "malformed atlas" would leave them to find the file themselves.
///
/// These are thrown, never fatal. A `fatalError` here would end the launch, and
/// a game whose sprites are missing can still show an error screen or fall back
/// to placeholder art. The caller catches the error, records its text, and
/// carries on.
public enum TextureAtlasError: Error, Equatable, Sendable {

  /// No `<Name>.1.json` in the bundle. Almost always a resource that did not
  /// make it into the package, or a name that does not match the files.
  case atlasNotFound(name: String, bundle: String)

  /// A file that should be there could not be read.
  case unreadable(file: String, reason: String)

  /// The map is not the JSON this loader understands.
  case malformedMap(file: String, reason: String)

  /// The page is not a PVR v3 container with RGBA8888 pixels or ASTC 4×4 blocks,
  /// plain or packed with LZFSE.
  case unsupportedPage(file: String, reason: String)

  /// The map's `meta.size` disagrees with the page's own header.
  case pageSizeMismatch(file: String, map: AtlasSize, page: AtlasSize)

  /// A sprite's sheet rect runs outside the page.
  case frameOutOfBounds(sprite: String, file: String, rect: AtlasRect, page: AtlasSize)

  /// Two sprite names collide once normalized to extensionless.
  case duplicateName(String, file: String)

  /// A sprite carries a pivot this loader will not guess at.
  case unsupportedPivot(sprite: String, file: String)

  /// The page is not premultiplied, or is not in the colour space SpriteKit
  /// will treat it as.
  case unsupportedPageColor(file: String, reason: String)
}

extension TextureAtlasError: CustomStringConvertible {
  public var description: String {
    switch self {
    case let .atlasNotFound(name, bundle):
      return """
        Sprite atlas '\(name)' was not found in \(bundle). Expected '\(name).1.json' \
        and the page it names, '\(name).1.pvr.lzfse' or '\(name).1.pvr' — check they \
        are listed in the package's resources.
        """

    case let .unreadable(file, reason):
      return "Could not read '\(file)': \(reason)."

    case let .malformedMap(file, reason):
      return "Sprite atlas map '\(file)' could not be read: \(reason)"

    case let .unsupportedPage(file, reason):
      return """
        Sprite atlas page '\(file)' is not usable: \(reason). Pages are PVR v3 \
        containers with RGBA8888 pixels or ASTC 4×4 blocks, plain or packed with \
        LZFSE — run the source image through `atlaspack convert`.
        """

    case let .pageSizeMismatch(file, map, page):
      return """
        Sprite atlas page '\(file)' is \(page.w)×\(page.h), but its map says \
        \(map.w)×\(map.h). The map and the page were produced by different \
        runs; re-pack, and commit both together.
        """

    case let .frameOutOfBounds(sprite, file, rect, page):
      return """
        Sprite '\(sprite)' in '\(file)' occupies \
        (\(rect.x), \(rect.y), \(rect.w)×\(rect.h)) which runs outside the \
        \(page.w)×\(page.h) page.
        """

    case let .duplicateName(name, file):
      return """
        Two sprites in '\(file)' are both named '\(name)' once the image \
        extension is stripped. Rename one — a name has to identify one sprite.
        """

    case let .unsupportedPivot(sprite, file):
      return """
        Sprite '\(sprite)' in '\(file)' declares a pivot other than the centre \
        (0.5, 0.5), which this loader will not guess at: producers disagree on \
        whether pivot y is measured from the top or the bottom, both readings \
        look correct, and the sprite would land up to its own height away with \
        nothing on screen to say so. Turn off "write pivot points" and set the \
        anchor at the call site.
        """

    case let .unsupportedPageColor(file, reason):
      return """
        Sprite atlas page '\(file)' \(reason). SpriteKit treats raw pixel data \
        as premultiplied sRGB, so this page would render with dark fringes \
        around every sprite. Run it through `atlaspack convert`.
        """
    }
  }
}
