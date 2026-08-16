// Copyright (c) 2026 Modaal.dev
// Licensed under the MIT License. See LICENSE file for details.

import ModaalSpriteKitSupport
import SpriteKit
// Scoped: `SceneMetrics` speaks `UnitPoint`, but a whole-module SwiftUI import
// would make `Button` ambiguous with the control these pages demonstrate.
import struct SwiftUI.UnitPoint

/// The shell every demo page shares: a title, a back button in the safe area,
/// and one layout hook that runs on init and on every size change.
///
/// The back button comes from this class, so a page that subclasses `SKScene`
/// directly has no way back to Home. `GalleryCatalogSpec` asserts that every
/// catalogued page's scene is a `DemoScene`, so that page fails a test instead
/// of shipping.
class DemoScene: SKScene {

  /// Called when the back button is tapped. Set by
  /// `GalleryRootViewController` when it presents the page.
  var onBack: (() -> Void)?

  private static let backButtonSize = CGSize(width: 88, height: 44)
  private static let edgeInset: CGFloat = 12

  private let titleLabel: ThemedLabel
  private let backButton: Button

  init(size: CGSize, title: String, identifier: String) {
    titleLabel = ThemedLabel(
      title, font: .systemFont(ofSize: 20, weight: .semibold), color: .white)
    titleLabel.name = "demo.title"
    titleLabel.verticalAlignmentMode = .center

    backButton = Button(texture: nil, size: Self.backButtonSize)
    backButton.name = "demo.back"
    backButton.color = SKColor(red: 0.22, green: 0.32, blue: 0.55, alpha: 1)
    backButton.accessibilityLabel = "Back"
    backButton.accessibilityIdentifier = "gallery.\(identifier).back"

    super.init(size: size)

    scaleMode = .resizeFill
    backgroundColor = SKColor(red: 0.10, green: 0.12, blue: 0.16, alpha: 1)

    let backLabel = ThemedLabel(
      "‹ Back", font: .systemFont(ofSize: 16, weight: .medium), color: .white)
    backLabel.verticalAlignmentMode = .center
    backButton.addChild(backLabel)
    // Assigned after `super.init` so the closure can capture `self` weakly —
    // the button is a child of this scene, so capturing it strongly would be a
    // cycle.
    backButton.action = { [weak self] in self?.onBack?() }

    addChild(titleLabel)
    addChild(backButton)

    buildContent()
    // Laid out immediately: offscreen rendering — which is what the screenshot
    // tests do — never presents the scene, so `didMove(to:)` never runs.
    layoutAll()
  }

  @available(*, unavailable)
  required init?(coder: NSCoder) {
    fatalError("init(coder:) is not supported")
  }

  override func didMove(to view: SKView) {
    super.didMove(to: view)
    layoutAll()
  }

  override func didChangeSize(_ oldSize: CGSize) {
    super.didChangeSize(oldSize)
    layoutAll()
  }

  // MARK: - Subclass hooks

  /// Build the page's own nodes. Called once, from `init`.
  func buildContent() {}

  /// Place the page's own nodes. Called from `init` and on every size change,
  /// so it must be safe to run more than once.
  func layoutContent(_ metrics: SceneMetrics) {}

  /// The area a page should lay its content in: the safe area, less the strip
  /// the title and back button occupy.
  func contentArea(_ metrics: SceneMetrics) -> CGRect {
    let safe = metrics.safeArea
    let chromeHeight = Self.edgeInset * 2 + Self.backButtonSize.height
    return CGRect(
      x: safe.minX,
      y: safe.minY,
      width: safe.width,
      height: max(0, safe.height - chromeHeight))
  }

  // MARK: - Private

  private func layoutAll() {
    let metrics = SceneMetrics(scene: self)
    let safe = metrics.safeArea

    backButton.position = CGPoint(
      x: safe.minX + Self.edgeInset + Self.backButtonSize.width / 2,
      y: safe.maxY - Self.edgeInset - Self.backButtonSize.height / 2)
    titleLabel.position = CGPoint(x: safe.midX, y: backButton.position.y)

    layoutContent(metrics)
  }
}
