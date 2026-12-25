// Copyright (c) 2026 Modaal.dev
// Licensed under the MIT License. See LICENSE file for details.

import ModaalSpriteKitSupport
import SpriteKit
import UIKit

/// `TextureFilledLabelNode`, and what `ThemedLabel` does about long text.
///
/// The heading is cut out of the same wood tile the Tiled screen fills the
/// background with: an `SKCropNode` masked by the text, which is the whole
/// implementation.
///
/// Below it are the three multi-line settings, each measured on this screen:
///
/// - `numberOfLines = 0` with a `preferredMaxLayoutWidth` wraps, and the width
///   holds.
/// - `numberOfLines = 2` with `.byTruncatingTail` drops the tail after
///   **three** lines, not two. SpriteKit draws `numberOfLines + 1` lines, so a
///   caller who wants k lines asks for k - 1, and a panel sized for the number
///   asked for overflows by one line.
/// - `numberOfLines = 1` renders the whole sentence on one line at its full
///   width: SpriteKit ignores `preferredMaxLayoutWidth` at one line, for every
///   line break mode, on a plain `SKLabelNode` too. The third label is that
///   case, which is why it runs past the other two. Two rendered lines is
///   therefore unreachable — one line does not wrap, and two draws three.
final class LabelsScene: DemoScene {

  /// Narrow enough that the sentence below wraps to four lines, so the limited
  /// label — three, at `numberOfLines = 2` — visibly drops one. At a width the
  /// text already fits within, a line limit changes nothing on screen.
  private static let wrapWidth: CGFloat = 220
  /// Filler. The string's only job is to be longer than `wrapWidth`, so it is
  /// lorem ipsum rather than a sentence a reader would try to read.
  private static let sentence =
    "Lorem ipsum dolor sit amet, consectetur adipiscing elit, sed do eiusmod "
    + "tempor incididunt ut labore et dolore."

  private let heading: TextureFilledLabelNode
  private let wrapped: ThemedLabel
  private let truncated: ThemedLabel
  private let unbroken: ThemedLabel
  private let legend: ThemedLabel
  private let retextButton: Button

  init(size: CGSize) {
    heading = TextureFilledLabelNode(
      text: "LEVEL ONE",
      font: .systemFont(ofSize: 44, weight: .heavy),
      fillTexture: GalleryArt.texture(GalleryArt.tileWood))
    heading.name = "labels.heading"
    // `TextureFilledLabelNode` is not an accessibility element by default.
    // This one is a heading, so it opts in; `accessibilityLabel` already
    // returns the text.
    heading.isAccessibilityElement = true
    heading.accessibilityTraits = .header
    if #available(iOS 17.0, *) {
      heading.accessibilityIdentifierBlock = { "gallery.labels.heading" }
    }

    wrapped = Self.makeLabel(name: "labels.wrapped")
    wrapped.numberOfLines = 0
    wrapped.lineBreakMode = .byWordWrapping
    wrapped.preferredMaxLayoutWidth = Self.wrapWidth

    truncated = Self.makeLabel(name: "labels.truncated")
    truncated.numberOfLines = 2
    truncated.lineBreakMode = .byTruncatingTail
    truncated.preferredMaxLayoutWidth = Self.wrapWidth

    unbroken = Self.makeLabel(name: "labels.unbroken")
    unbroken.numberOfLines = 1
    unbroken.lineBreakMode = .byTruncatingTail
    unbroken.preferredMaxLayoutWidth = Self.wrapWidth

    legend = ThemedLabel(
      "Wrapped · numberOfLines = 2, which draws three · numberOfLines = 1, "
      + "which ignores preferredMaxLayoutWidth",
      font: .systemFont(ofSize: 13), color: SKColor(white: 1, alpha: 0.7))
    legend.name = "labels.legend"
    legend.verticalAlignmentMode = .center

    retextButton = makeGalleryButton(
      title: "Rename", name: "labels.retext", identifier: "gallery.labels.retext")

    super.init(size: size, title: "Labels", identifier: "labels")

    retextButton.action = { [weak self] in self?.rename() }
  }

  override func buildContent() {
    addChild(heading)
    addChild(wrapped)
    addChild(truncated)
    addChild(unbroken)
    addChild(legend)
    addChild(retextButton)
  }

  override func layoutContent(_ metrics: SceneMetrics) {
    let area = contentArea(metrics)

    heading.position = CGPoint(x: area.midX, y: area.maxY - 60)
    retextButton.position = CGPoint(x: area.midX, y: area.maxY - 120)

    // Spaced for the block heights rather than by eye: the wrapped label draws
    // four lines at this width and the limited one three, so anything closer
    // has them touching on a short screen.
    let column = area.midX
    wrapped.position = CGPoint(x: column, y: area.midY - 4)
    truncated.position = CGPoint(x: column, y: area.midY - 100)
    unbroken.position = CGPoint(x: column, y: area.midY - 150)
    legend.position = CGPoint(x: area.midX, y: area.minY + 24)
  }

  // MARK: - Private

  private static func makeLabel(name: String) -> ThemedLabel {
    let label = ThemedLabel(
      sentence, font: .systemFont(ofSize: 15), color: .white)
    label.name = name
    label.verticalAlignmentMode = .center
    return label
  }

  /// The masked label re-cuts its fill on every text change, so a heading that
  /// changes with the level costs one assignment.
  private func rename() {
    heading.text = heading.text == "LEVEL ONE" ? "LEVEL TWO" : "LEVEL ONE"
  }
}
