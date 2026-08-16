// Copyright (c) 2026 Modaal.dev
// Licensed under the MIT License. See LICENSE file for details.

import Combine
import ModaalSpriteKitSupport
import ModaalSpriteKitUtils
import SpriteKit
import UIKit

/// `NineSliceNode` resized live, with a soft shadow behind it.
///
/// Two sliders drive the panel's width and height. The corners hold their
/// authored size at every setting while the edges and the middle absorb the
/// change — which is the whole claim, and is easier to believe while dragging
/// than from a screenshot.
///
/// The shadow behind it is the extreme case: `shadow-soft.png` is 129 pt
/// square and its cap insets are 64, so its centre is one source pixel
/// stretched across the whole panel. A soft shadow of any size therefore ships
/// as a 1 KB file.
final class PanelsScene: DemoScene {

  private static let panelCapInsets = UIEdgeInsets(top: 20, left: 20, bottom: 20, right: 20)
  private static let shadowCapInsets = UIEdgeInsets(top: 64, left: 64, bottom: 64, right: 64)
  private static let shadowMargin: CGFloat = 18
  private static let minimumPanelSize = CGSize(width: 140, height: 100)

  private let shadow: NineSliceNode
  private let panel: NineSliceNode
  private let widthSlider: Slider
  private let heightSlider: Slider
  private let caption: ThemedLabel

  /// Where the sliders start, so the recorded screenshot is a fixed panel
  /// rather than whatever the last drag left behind.
  private static let initialWidthFraction: CGFloat = 0.55
  private static let initialHeightFraction: CGFloat = 0.45

  init(size: CGSize) {
    panel = NineSliceNode(
      texture: GalleryArt.texture(GalleryArt.panel),
      capInsets: Self.panelCapInsets,
      size: Self.minimumPanelSize)
    panel.name = "panels.panel"

    shadow = NineSliceNode(
      texture: GalleryArt.texture(GalleryArt.shadowSoft),
      capInsets: Self.shadowCapInsets,
      size: Self.minimumPanelSize)
    shadow.name = "panels.shadow"
    shadow.zPosition = -1
    shadow.alpha = 0.75

    widthSlider = Self.makeSlider(
      name: "panels.width",
      identifier: "gallery.panels.width",
      label: "Panel width",
      value: Self.initialWidthFraction)
    heightSlider = Self.makeSlider(
      name: "panels.height",
      identifier: "gallery.panels.height",
      label: "Panel height",
      value: Self.initialHeightFraction)

    caption = ThemedLabel(
      "", font: .systemFont(ofSize: 14), color: SKColor(white: 1, alpha: 0.85))
    caption.name = "panels.caption"
    caption.verticalAlignmentMode = .center

    super.init(size: size, title: "Panels", identifier: "panels")

    // Both sliders re-lay the panel; the value is read back inside `layout`,
    // so the closures need carry nothing but the request to re-run it.
    widthSlider.valuePublisher
      .sink { [weak self] _ in self?.resizePanel() }
      .store(in: &cancellables)
    heightSlider.valuePublisher
      .sink { [weak self] _ in self?.resizePanel() }
      .store(in: &cancellables)
  }

  override func buildContent() {
    addChild(shadow)
    addChild(panel)
    addChild(widthSlider)
    addChild(heightSlider)
    addChild(caption)
  }

  override func layoutContent(_ metrics: SceneMetrics) {
    let area = contentArea(metrics)

    let sliderWidth = min(320, area.width - 48)
    widthSlider.setContentSize(
      CGSize(width: sliderWidth, height: 44), trackHeight: 4, thumbDiameter: 22)
    heightSlider.setContentSize(
      CGSize(width: sliderWidth, height: 44), trackHeight: 4, thumbDiameter: 22)

    heightSlider.position = CGPoint(x: area.midX, y: area.minY + 34)
    widthSlider.position = CGPoint(x: area.midX, y: area.minY + 82)
    caption.position = CGPoint(x: area.midX, y: area.minY + 124)

    let stage = panelStage(in: area)
    panel.position = CGPoint(x: stage.midX, y: stage.midY)
    shadow.position = panel.position

    resizePanel()
  }

  // MARK: - Private

  private var cancellables = Set<AnyCancellable>()

  private static func makeSlider(
    name: String, identifier: String, label: String, value: CGFloat) -> Slider {
      let slider = Slider(
        size: CGSize(width: 320, height: 44),
        trackHeight: 4,
        thumbDiameter: 22,
        trackColor: SKColor(white: 1, alpha: 0.25),
        fillColor: SKColor(red: 0.42, green: 0.62, blue: 0.95, alpha: 1),
        thumbColor: .white,
        value: value)
      slider.name = name
      slider.accessibilityLabel = label
      slider.accessibilityIdentifier = identifier
      return slider
    }

  /// The part of the content area the panel may occupy: everything above the
  /// caption and the two sliders.
  private func panelStage(in area: CGRect) -> CGRect {
    let controlsHeight: CGFloat = 148
    return CGRect(
      x: area.minX + 24,
      y: area.minY + controlsHeight,
      width: max(Self.minimumPanelSize.width, area.width - 48),
      height: max(Self.minimumPanelSize.height, area.height - controlsHeight - 20))
  }

  /// Map the two slider values onto the panel's size, and follow with the
  /// shadow — which is drawn a fixed margin larger on every side, the way a
  /// drop shadow behaves.
  private func resizePanel() {
    let stage = panelStage(in: contentArea(SceneMetrics(scene: self)))

    let size = CGSize(
      width: lerp(Self.minimumPanelSize.width, stage.width, widthSlider.value),
      height: lerp(Self.minimumPanelSize.height, stage.height, heightSlider.value))

    panel.size = size
    shadow.size = CGSize(
      width: size.width + Self.shadowMargin * 2,
      height: size.height + Self.shadowMargin * 2)

    caption.displayText =
      "\(Int(size.width.rounded())) × \(Int(size.height.rounded())) pt from one texture."
  }
}
