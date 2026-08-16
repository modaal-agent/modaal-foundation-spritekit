// Copyright (c) 2026 Modaal.dev
// Licensed under the MIT License. See LICENSE file for details.

import ModaalSpriteKitSupport
import SpriteKit
// Scoped: `SceneMetrics` speaks `UnitPoint`, but a whole-module SwiftUI
// import would make `Button` ambiguous with the control this scene lists.
import struct SwiftUI.UnitPoint

/// The landing screen: the gallery title and one `Button` per catalog page,
/// over a `TiledNode` background.
///
/// Layout is recomputed from `SceneMetrics` on every size change, so rotating
/// the device re-lays the list out rather than stretching it — the same rule
/// every demo page follows. The background is the same rule applied to art:
/// one 256 pt square covers both orientations, so Home ships no second image
/// and makes no runtime choice between a portrait and a landscape one.
final class HomeScene: SKScene {

  /// Absolute point values, used as-is on every screen size; only positions
  /// derive from the scene's geometry.
  private static let pageButtonSize = CGSize(width: 260, height: 52)
  private static let pageButtonSpacing: CGFloat = 16

  /// The tile's authored size, so the wood grain is drawn at 1:1.
  private static let tileSize = CGSize(width: 256, height: 256)

  private let catalog: [GalleryPage]
  private let onSelect: (GalleryPage) -> Void

  private let background: TiledNode
  private let scrim: SKSpriteNode

  private let titleLabel: ThemedLabel = {
    let label = ThemedLabel(
      "Controls Gallery",
      font: .systemFont(ofSize: 28, weight: .bold),
      color: .white)
    label.name = "home.title"
    label.verticalAlignmentMode = .center
    return label
  }()

  private var emptyHint: ThemedLabel?
  private var pageButtons: [Button] = []

  init(
    size: CGSize,
    catalog: [GalleryPage],
    onSelect: @escaping (GalleryPage) -> Void) {
      self.catalog = catalog
      self.onSelect = onSelect

      background = TiledNode(
        texture: GalleryArt.texture(GalleryArt.tileWood),
        size: size,
        tileSize: Self.tileSize)
      background.name = "home.background"
      background.zPosition = -20

      // The wood is light and the list is white-on-blue, so the tile carries a
      // scrim rather than the type carrying a shadow: one node, and the
      // contrast holds wherever the grain happens to land behind a label.
      scrim = SKSpriteNode(
        color: SKColor(red: 0.10, green: 0.12, blue: 0.16, alpha: 0.62), size: size)
      scrim.name = "home.scrim"
      scrim.zPosition = -10

      super.init(size: size)
      scaleMode = .resizeFill
      backgroundColor = SKColor(red: 0.10, green: 0.12, blue: 0.16, alpha: 1)
      buildNodes()
      // Lay out immediately: offscreen rendering (the screenshot tests) never
      // presents the scene, so `didMove(to:)` never runs for it.
      layout()
    }

  @available(*, unavailable)
  required init?(coder: NSCoder) {
    fatalError("init(coder:) is not supported")
  }

  override func didMove(to view: SKView) {
    super.didMove(to: view)
    layout()
  }

  override func didChangeSize(_ oldSize: CGSize) {
    super.didChangeSize(oldSize)
    layout()
  }

  private func buildNodes() {
    addChild(background)
    addChild(scrim)
    addChild(titleLabel)

    guard !catalog.isEmpty else {
      let hint = ThemedLabel(
        "No pages yet — each control adds its own.",
        font: .systemFont(ofSize: 15),
        color: SKColor(white: 1, alpha: 0.55))
      hint.name = "home.emptyHint"
      hint.verticalAlignmentMode = .center
      addChild(hint)
      emptyHint = hint
      return
    }

    // `onSelect` is captured by value so the action closure never references
    // the scene: no cycle through scene → button → action.
    pageButtons = catalog.map { [onSelect] page in
      let button = Button(texture: nil, size: Self.pageButtonSize) {
        onSelect(page)
      }
      button.name = "home.page.\(page.id)"
      button.color = SKColor(red: 0.22, green: 0.32, blue: 0.55, alpha: 1)
      button.accessibilityLabel = page.title
      button.accessibilityIdentifier = "gallery.home.\(page.id)"

      let label = ThemedLabel(
        page.title,
        font: .systemFont(ofSize: 17, weight: .semibold),
        color: .white)
      label.verticalAlignmentMode = .center
      button.addChild(label)

      addChild(button)
      return button
    }
  }

  private func layout() {
    let metrics = SceneMetrics(scene: self)

    // Both cover the whole scene, chrome included: a background that stopped
    // at the safe area would leave bands under the notch and the home
    // indicator. Sized rather than rebuilt, so the pass stays idempotent and
    // the tile phase — anchored at the node's origin — does not slide.
    let center = metrics.position(at: .center)
    background.size = metrics.sceneSize
    background.position = center
    scrim.size = metrics.sceneSize
    scrim.position = center

    titleLabel.position = metrics.safeAreaPosition(at: UnitPoint(x: 0.5, y: 0.1))
    emptyHint?.position = metrics.position(at: .center)

    // The list grows downward from just under the title.
    let step = Self.pageButtonSize.height + Self.pageButtonSpacing
    let top = titleLabel.position.y - 64
    let centerX = metrics.position(at: .center).x
    for (index, button) in pageButtons.enumerated() {
      button.position = CGPoint(x: centerX, y: top - step * CGFloat(index))
    }
  }
}
