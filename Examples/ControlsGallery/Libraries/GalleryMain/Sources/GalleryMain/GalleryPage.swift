// Copyright (c) 2026 Modaal.dev
// Licensed under the MIT License. See LICENSE file for details.

import SpriteKit

/// One demo screen in the gallery.
///
/// A page is a value: a stable identifier, the title Home puts on its button,
/// and a factory that produces a fresh scene each time the page is opened.
/// Scenes are not cached — leaving a page tears its scene down, so every visit
/// exercises the demoed control's setup path from scratch.
public struct GalleryPage: Identifiable {

  /// Stable identifier. Used in accessibility identifiers
  /// (`gallery.home.<id>`) and as the screenshot reference name for the
  /// page's rendering test.
  public let id: String

  /// The label on the page's Home button.
  public let title: String

  /// Creates the page's scene at the given initial size.
  ///
  /// The scene is presented with `scaleMode == .resizeFill` and must lay
  /// itself out again in `didChangeSize(_:)` — every gallery screen supports
  /// rotation, and the initial size can be `.zero` when the hosting view has
  /// not been laid out yet.
  public let makeScene: @MainActor (_ size: CGSize) -> SKScene

  public init(
    id: String,
    title: String,
    makeScene: @escaping @MainActor (_ size: CGSize) -> SKScene) {
      self.id = id
      self.title = title
      self.makeScene = makeScene
    }
}
