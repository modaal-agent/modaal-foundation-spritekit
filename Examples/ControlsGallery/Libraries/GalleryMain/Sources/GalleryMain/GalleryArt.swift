// Copyright (c) 2026 Modaal.dev
// Licensed under the MIT License. See LICENSE file for details.

import ModaalSpriteKitSupport
import SpriteKit
import UIKit

/// The gallery's artwork, by name.
///
/// Every page goes through here rather than reaching for a bundle itself, so a
/// page never learns where its texture came from. There are two sources:
///
/// - **The packed `Gallery` atlas** — eight sprites on one page, read by
///   `TextureAtlasLoader` from this target's resource bundle. `GallerySprite`
///   is generated from the artwork by `Scripts/pack-atlases.sh`, so a renamed
///   or deleted PNG is a compile error here instead of a `nil` at runtime.
/// - **`tileWood`, a loose PNG.** `TiledNode`'s shader path wraps the sampling
///   coordinate across the whole texture, so a tile sharing a page with other
///   sprites would repeat them. The Tiled backgrounds screen forces that path
///   to compare it against the sprite grid, so this one texture owns its whole
///   image and stays out of the atlas.
enum GalleryArt {

  // MARK: - Atlas sprites

  /// A rounded wooden panel with the border detail in its corners, for
  /// `NineSliceNode`.
  static let panel = GallerySprite.panel

  /// A soft drop shadow whose middle is one flat colour, so cap insets of 64
  /// leave a centre of exactly one source pixel.
  static let shadowSoft = GallerySprite.shadowSoft

  /// The progress bar's groove and its filled portion.
  static let progressTrack = GallerySprite.progressTrack
  static let progressFill = GallerySprite.progressFill

  /// The checkbox's two states. There is no third picture, so the checkbox page
  /// builds a two-state control and shows what `.mixed` falls back to.
  static let checkboxOff = GallerySprite.checkboxOff
  static let checkboxOn = GallerySprite.checkboxOn

  /// The modal's dismiss button, normal and pressed.
  static let buttonClose = GallerySprite.buttonClose
  static let buttonClosePressed = GallerySprite.buttonClosePressed

  /// The texture for `sprite`, or a flat magenta placeholder if the atlas did
  /// not load.
  ///
  /// `texture(named:)` rather than `spriteNode(for:)`: `atlaspack pack` writes
  /// untrimmed, unrotated frames, which an `SKTexture` can express. A trimmed
  /// or rotated sprite comes back `nil` from this accessor and needs the node
  /// one, which carries the rotation and the trim offset on a child.
  ///
  /// Cached, so repeated lookups of one sprite hand back the same object. Each
  /// call to `texture(named:)` builds a fresh `SKTexture` over the same page
  /// pixels, and `DemoPagesSpec` compares a node's texture against this by
  /// identity.
  @MainActor
  static func texture(_ sprite: GallerySprite) -> SKTexture {
    if let cached = cache[sprite] {
      return cached
    }
    guard let texture = atlas?.texture(named: sprite) else {
      return placeholder
    }
    cache[sprite] = texture
    return texture
  }

  // MARK: - Loose textures

  /// A seamless 256 pt wood tile: `TiledNode`'s demo, and the reason that
  /// screen needs no per-orientation artwork. Outside the atlas — see the
  /// type's documentation.
  @MainActor
  static let tileWood: SKTexture = {
    guard
      let url = Bundle.module.url(
        forResource: "tile-wood",
        withExtension: "png",
        subdirectory: "Textures"),
      let data = try? Data(contentsOf: url),
      let image = UIImage(data: data)
    else {
      return placeholder
    }
    return SKTexture(image: image)
  }()

  // MARK: - The atlas

  /// The loaded atlas, or `nil` if it could not be read.
  ///
  /// `try?` and a placeholder texture rather than a trap: a gallery that cannot
  /// find its artwork still shows its layout, and `GalleryArtSpec` fails on the
  /// unloadable atlas before any screen draws magenta.
  @MainActor
  static let atlas: LoadedAtlas? = try? TextureAtlasLoader()
    .loadAtlas(AtlasDescriptor(name: "Gallery", bundle: .module))

  // MARK: - Private

  @MainActor
  private static var cache = [GallerySprite: SKTexture]()

  /// A magenta rectangle is visible on screen, where a missing texture draws
  /// nothing at all.
  @MainActor
  private static let placeholder: SKTexture = {
    let format = UIGraphicsImageRendererFormat()
    format.scale = 1
    let image = UIGraphicsImageRenderer(size: CGSize(width: 8, height: 8), format: format)
      .image { context in
        UIColor.magenta.setFill()
        context.fill(CGRect(x: 0, y: 0, width: 8, height: 8))
      }
    return SKTexture(image: image)
  }()
}
