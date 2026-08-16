// Copyright (c) 2026 Modaal.dev
// Licensed under the MIT License. See LICENSE file for details.

import ModaalSpriteKitSupport
import SpriteKit
import UIKit

/// The gallery's artwork, by name.
///
/// Every sprite is a frame in the packed `Gallery` atlas, read by
/// `TextureAtlasLoader` from this target's resource bundle. Pages go through
/// here rather than reaching for a bundle themselves, so a page never learns
/// where its texture came from.
///
/// `GallerySprite` is generated from the artwork by `Scripts/pack-atlases.sh`,
/// so a renamed or deleted PNG is a compile error here instead of a `nil` at
/// runtime.
enum GalleryArt {

  // MARK: - Atlas sprites

  /// A seamless 256 pt wood tile: `TiledNode`'s demo, and the reason that
  /// screen needs no per-orientation artwork.
  ///
  /// It is a frame like any other, and the Tiled backgrounds screen draws it
  /// through `TiledNode`'s shader path — which reads a frame correctly given
  /// an extruded page, which `atlaspack` writes by default.
  static let tileWood = GallerySprite.tileWood

  /// A rounded wooden panel with the border detail in its corners, for
  /// `NineSliceNode`.
  static let panel = GallerySprite.panel

  /// A soft drop shadow whose middle is one flat colour, so cap insets of 64
  /// leave a centre of exactly one source pixel.
  static let shadowSoft = GallerySprite.shadowSoft

  /// The progress bar's groove and its filled portion.
  static let progressTrack = GallerySprite.progressTrack
  static let progressFill = GallerySprite.progressFill

  /// The slider's track and thumb: a 696×52 rope with a ring at each end, and
  /// a 44 pt wooden knob. The rings are 48 pt of the strip at either end, which
  /// is what the page holds with cap insets; everything between them stretches
  /// to whatever width the layout gives the control.
  static let sliderTrack = GallerySprite.sliderTrack
  static let sliderThumb = GallerySprite.sliderThumb

  /// The checkbox's two states. There is no third picture, so the checkbox page
  /// builds a two-state control and shows what `.mixed` falls back to.
  static let checkboxOff = GallerySprite.checkboxOff
  static let checkboxOn = GallerySprite.checkboxOn

  /// The modal's dismiss button, normal and pressed.
  static let buttonClose = GallerySprite.buttonClose
  static let buttonClosePressed = GallerySprite.buttonClosePressed

  /// A wooden icon button, normal and pressed — the pair `Button` swaps
  /// between on touch-down and touch-up.
  static let buttonPrimary = GallerySprite.buttonPrimary
  static let buttonPrimaryPressed = GallerySprite.buttonPrimaryPressed

  /// What a button shows once it is disabled. A different glyph rather than a
  /// dimmed copy of the primary one: the art set has no dimmed variant, and a
  /// visibly different picture demonstrates `setTexture(_:forState:)` more
  /// plainly than a subtle one would.
  static let buttonDisabled = GallerySprite.buttonDisabled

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
