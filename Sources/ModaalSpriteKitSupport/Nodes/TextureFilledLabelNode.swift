// Copyright (c) 2026 Modaal.dev
// Licensed under the MIT License. See LICENSE file for details.

import SpriteKit
import UIKit

/// Text painted with a texture instead of a colour — wood, metal, foil.
///
/// An `SKCropNode` whose mask is the text and whose child is the fill: the
/// glyphs are the stencil, so each letter shows the part of the texture behind
/// it. That is the whole implementation. It is not a shader because a fragment
/// shader over the glyphs needs the fill's texture coordinates as a uniform,
/// recalculated on every text change; the crop node produces the same result
/// from SpriteKit's stencil pass and holds no uniform.
///
/// The mask is a `ThemedLabel`, so a `UIFont` the caller resolved renders as
/// itself here, including the system font — see `ThemedLabel` for what
/// `SKLabelNode(fontNamed:)` does instead.
///
/// `calculateAccumulatedFrame()` reports the fill's rect, which is the text's
/// own bounds grown by `fillPadding` on each side: the fill is drawn slightly
/// proud of the glyphs so the mask does not clip its own edge pixels. An empty
/// string draws nothing and reports a few points square, which is what
/// `SKLabelNode` reports for a label with no glyphs.
///
/// `isAccessibilityElement` stays `false`, as for decorative art. A caller
/// using one as a heading sets it to `true` and gets the text read out, since
/// `accessibilityLabel` defaults to it.
public final class TextureFilledLabelNode: SKNode {

  /// The displayed text. Assigning re-renders and re-sizes the fill.
  public var text: String {
    get { label.displayText }
    set {
      guard newValue != label.displayText else { return }
      label.displayText = newValue
      layoutFill()
    }
  }

  /// How far the fill is drawn beyond the text's reported bounds, in points.
  ///
  /// `SKLabelNode`'s frame bounds the glyphs, and antialiasing puts partial
  /// coverage just outside it; a fill cut to the frame exactly can leave those
  /// edge pixels unpainted.
  ///
  /// `nonisolated` because it is a constant: `SKNode` is main-actor isolated,
  /// so without this a caller doing layout arithmetic off the main actor gets a
  /// concurrency warning for reading a number.
  public nonisolated static let fillPadding: CGFloat = 1

  /// - Parameters:
  ///   - text: The text to draw.
  ///   - font: A resolved `UIFont` — from `FontLoader` for a packaged font, or
  ///     `UIFont.systemFont` — not a font *name*.
  ///   - fillTexture: The picture the glyphs are cut from. It is stretched to
  ///     the text's bounds, so a texture with framed edges is distorted by that
  ///     stretch; an even texture is the case this is built for.
  public init(text: String, font: UIFont, fillTexture: SKTexture) {
    // The mask is read for coverage, not colour: any opaque colour cuts the
    // same shape, and white renders legibly if a caller draws the mask directly
    // while debugging.
    label = ThemedLabel(text, font: font, color: .white)
    fill = SKSpriteNode(texture: fillTexture)

    super.init()

    crop.maskNode = label
    crop.addChild(fill)
    addChild(crop)

    layoutFill()
  }

  @available(*, unavailable)
  public required init?(coder aDecoder: NSCoder) {
    fatalError("init(coder:) has not been implemented")
  }

  // MARK: - Accessibility

  /// Defaults to the text, so a caller that opts this node into the
  /// accessibility tree does not have to repeat the string it already passed.
  public override var accessibilityLabel: String? {
    get { assignedAccessibilityLabel ?? text }
    set { assignedAccessibilityLabel = newValue }
  }

  // MARK: - Private

  /// Kept here rather than in `super`, which answers with the node's `name` when
  /// it was assigned no label. SpriteKit does so once iOS reads the elements.
  private var assignedAccessibilityLabel: String?

  private let crop = SKCropNode()

  // Internal rather than private: the spec asserts that the fill tracks the
  // mask's bounds, which is not observable from outside the node. Neither is
  // part of the public API.
  let label: ThemedLabel
  let fill: SKSpriteNode

  private func layoutFill() {
    // The mask node is a stencil rather than a child, so its frame has to be
    // asked for directly — `crop.calculateAccumulatedFrame()` reports the
    // children it clips, which is the fill this method is about to size.
    //
    // The empty string needs no special case. SpriteKit reports a degenerate
    // 2x2 frame for a label with no glyphs rather than a zero one, so the fill
    // is never sized to zero, and the mask that label produces has no coverage,
    // so the crop passes nothing through. (Both measured. An empty *mask node*
    // is not the `maskNode = nil` case, which disables cropping and would draw
    // the fill in full.)
    let bounds = label.calculateAccumulatedFrame()
    let padded = bounds.insetBy(dx: -Self.fillPadding, dy: -Self.fillPadding)
    fill.size = padded.size
    fill.position = CGPoint(x: padded.midX, y: padded.midY)
  }
}
