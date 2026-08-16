// Copyright (c) 2026 Modaal.dev
// Licensed under the MIT License. See LICENSE file for details.

import SpriteKit
import UIKit

/// The gallery's artwork, by name.
///
/// Every page goes through here rather than reaching for a bundle itself, so
/// the art can move — into a packed atlas read by `TextureAtlasLoader`, say —
/// by changing this one type. `GalleryArtSpec` asserts that every name below
/// resolves, so a renamed or dropped file fails a test instead of drawing
/// nothing.
enum GalleryArt {

  /// A seamless 256 pt wood tile: `TiledNode`'s demo, and the reason that
  /// screen needs no per-orientation artwork.
  static let tileWood = "tile-wood"

  /// A rounded wooden panel with the border detail in its corners, for
  /// `NineSliceNode`.
  static let panel = "panel"

  /// A soft drop shadow whose middle is one flat colour, so cap insets of 64
  /// leave a centre of exactly one source pixel.
  static let shadowSoft = "shadow-soft"

  /// The progress bar's groove and its filled portion.
  static let progressTrack = "progress-track"
  static let progressFill = "progress-fill"

  /// The checkbox's two states. There is no third picture, so the checkbox page
  /// builds a two-state control and shows what `.mixed` falls back to.
  static let checkboxOff = "checkbox-off"
  static let checkboxOn = "checkbox-on"

  /// The modal's dismiss button, normal and pressed.
  static let buttonClose = "button-close"
  static let buttonClosePressed = "button-close-pressed"

  /// Every name this type vends, for the test that checks they all resolve.
  static let allNames = [
    tileWood, panel, shadowSoft, progressTrack, progressFill,
    checkboxOff, checkboxOn, buttonClose, buttonClosePressed,
  ]

  /// The texture for `name`, or a flat magenta placeholder if it is missing.
  ///
  /// A magenta rectangle is visible on screen, where a missing texture draws
  /// nothing at all. `GalleryArtSpec` fails before either reaches a screen.
  @MainActor
  static func texture(_ name: String) -> SKTexture {
    if let cached = cache[name] {
      return cached
    }
    guard
      let url = Bundle.module.url(forResource: name, withExtension: "png", subdirectory: "Art"),
      let data = try? Data(contentsOf: url),
      let image = UIImage(data: data)
    else {
      return placeholder
    }
    let texture = SKTexture(image: image)
    cache[name] = texture
    return texture
  }

  /// Whether `name` is present in the bundle at all — what the test asserts,
  /// separately from what `texture(_:)` hands back.
  static func isPresent(_ name: String) -> Bool {
    Bundle.module.url(forResource: name, withExtension: "png", subdirectory: "Art") != nil
  }

  @MainActor
  private static var cache = [String: SKTexture]()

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
