// Copyright (c) 2026 Modaal.dev
// Licensed under the MIT License. See LICENSE file for details.

import ModaalSpriteKitSupport
import SpriteKit
import UIKit

/// `ProgressBarNode` driven by three buttons.
///
/// The step buttons move the bar immediately; "Animate" runs it to full over
/// its `animationDuration`, which is the case that separates what the bar
/// *means* from what it currently *shows* — the readout below updates at once
/// while the fill is still travelling.
///
/// The bar reads out as a percentage to VoiceOver. It is the one node on these
/// three pages that is an accessibility element: the panel and the tiled
/// background are decoration, a progress readout is interface.
final class ProgressScene: DemoScene {

  /// Both textures are horizontal strips with rounded ends, so only the left
  /// and right caps are held; the height is stretched from a few source rows.
  private static let trackCapInsets = UIEdgeInsets(top: 0, left: 6, bottom: 0, right: 6)
  private static let fillCapInsets = UIEdgeInsets(top: 0, left: 7, bottom: 0, right: 7)
  private static let barHeight: CGFloat = 20
  private static let maximumBarWidth: CGFloat = 480

  /// A value that is neither empty nor full, so the recorded screenshot shows
  /// a fill with both of its caps drawn.
  private static let initialProgress: CGFloat = 0.35

  private let bar: ProgressBarNode
  private let readout: ThemedLabel
  private let decrementButton: Button
  private let incrementButton: Button
  private let animateButton: Button

  init(size: CGSize) {
    bar = ProgressBarNode(
      trackTexture: GalleryArt.texture(GalleryArt.progressTrack),
      trackCapInsets: Self.trackCapInsets,
      fillTexture: GalleryArt.texture(GalleryArt.progressFill),
      fillCapInsets: Self.fillCapInsets,
      size: CGSize(width: Self.maximumBarWidth, height: Self.barHeight),
      fillInset: 3)
    bar.name = "progress.bar"
    bar.accessibilityLabel = "Download progress"
    bar.accessibilityIdentifier = "gallery.progress.bar"
    bar.setProgress(Self.initialProgress)

    readout = ThemedLabel(
      "", font: .systemFont(ofSize: 15), color: SKColor(white: 1, alpha: 0.85))
    readout.name = "progress.readout"
    readout.verticalAlignmentMode = .center

    decrementButton = makeGalleryButton(
      title: "−10%", name: "progress.decrement",
      identifier: "gallery.progress.decrement", size: CGSize(width: 96, height: 40))
    incrementButton = makeGalleryButton(
      title: "+10%", name: "progress.increment",
      identifier: "gallery.progress.increment", size: CGSize(width: 96, height: 40))
    animateButton = makeGalleryButton(
      title: "Animate", name: "progress.animate",
      identifier: "gallery.progress.animate", size: CGSize(width: 116, height: 40))

    super.init(size: size, title: "Progress", identifier: "progress")

    decrementButton.action = { [weak self] in self?.step(by: -0.1) }
    incrementButton.action = { [weak self] in self?.step(by: 0.1) }
    animateButton.action = { [weak self] in self?.animateToFull() }
  }

  override func buildContent() {
    addChild(bar)
    addChild(readout)
    addChild(decrementButton)
    addChild(incrementButton)
    addChild(animateButton)
    updateReadout()
  }

  override func layoutContent(_ metrics: SceneMetrics) {
    let area = contentArea(metrics)

    // Narrower than the design width on a phone in portrait; the bar re-lays
    // rather than overflowing, which is what its `size` setter is for.
    bar.size = CGSize(
      width: min(Self.maximumBarWidth, area.width - 48), height: Self.barHeight)
    bar.position = CGPoint(x: area.midX, y: area.midY + 20)

    readout.position = CGPoint(x: area.midX, y: bar.position.y - 34)

    let row = area.midY - 100
    decrementButton.position = CGPoint(x: area.midX - 116, y: row)
    incrementButton.position = CGPoint(x: area.midX, y: row)
    animateButton.position = CGPoint(x: area.midX + 126, y: row)
  }

  // MARK: - Private

  private func step(by delta: CGFloat) {
    bar.setProgress(bar.progress + delta)
    updateReadout()
  }

  private func animateToFull() {
    // Deliberately reads `progress` straight after setting it: the readout
    // shows 100% while the fill is still moving, which is the property the
    // node's own spec pins.
    bar.setProgress(bar.progress >= 1 ? 0 : 1, animated: true)
    updateReadout()
  }

  private func updateReadout() {
    readout.displayText = "\(Int((bar.progress * 100).rounded()))% — VoiceOver reads the same."
  }
}
