// Copyright (c) 2026 Modaal.dev
// Licensed under the MIT License. See LICENSE file for details.

import ModaalSpriteKitUtils
import SpriteKit
import UIKit

/// A determinate horizontal progress bar drawn from two textures.
///
/// The track and the fill are each a `NineSliceNode`, so both are authored once
/// at any convenient size and stretch to the bar the layout asks for — the
/// rounded caps stay round at every width. The fill is drawn at its full length
/// and revealed by a crop mask, which is what keeps those caps intact: scaling
/// the fill sprite to the progress instead would squash its left cap as the bar
/// empties.
///
/// The content is centred on the node's origin.
///
/// An accessibility element, unlike the decorative nodes beside it: a progress
/// readout is interface, and a player using VoiceOver has no other way to learn
/// how far along a download or a level load is. It carries no trait — it is not
/// adjustable, because nothing here responds to touch — and reads its value as
/// a percentage.
public final class ProgressBarNode: SKNode, UIAccessibilityIdentification {

  /// How full the bar is, `0...1`.
  public private(set) var progress: CGFloat = 0

  /// How long an animated change takes.
  public var animationDuration: TimeInterval = 0.2

  /// The bar's size, in points.
  ///
  /// Setting it re-lays the track, the fill and the reveal mask at the current
  /// `progress`, and cancels an animation in flight — the bar lands at the
  /// value it already reports rather than finishing a move against geometry
  /// that no longer exists. A bar laid out as a fraction of the screen needs
  /// this on every rotation.
  public var size: CGSize {
    get { contentSize }
    set {
      guard newValue != contentSize else { return }
      contentSize = newValue
      fillSize = CGSize(
        width: max(0, newValue.width - fillInset * 2),
        height: max(0, newValue.height - fillInset * 2))

      track.size = newValue
      fill.size = fillSize
      mask.position = CGPoint(x: -fillSize.width / 2, y: 0)
      mask.removeAction(forKey: Self.revealActionKey)
      layoutMask(revealing: fillSize.width * progress)
    }
  }

  public init(
    trackTexture: SKTexture,
    trackCapInsets: UIEdgeInsets,
    fillTexture: SKTexture,
    fillCapInsets: UIEdgeInsets,
    size: CGSize,
    fillInset: CGFloat = 0) {
      contentSize = size
      self.fillInset = fillInset
      fillSize = CGSize(
        width: max(0, size.width - fillInset * 2),
        height: max(0, size.height - fillInset * 2))

      track = NineSliceNode(texture: trackTexture, capInsets: trackCapInsets, size: size)
      fill = NineSliceNode(
        texture: fillTexture, capInsets: fillCapInsets, size: fillSize)
      mask = SKSpriteNode(color: .white, size: CGSize(width: 0, height: fillSize.height))
      crop = SKCropNode()

      super.init()

      // The mask grows rightwards from the fill's left edge, so its anchor is
      // its own left edge rather than its centre.
      mask.anchorPoint = CGPoint(x: 0, y: 0.5)
      mask.position = CGPoint(x: -fillSize.width / 2, y: 0)

      crop.maskNode = mask
      crop.addChild(fill)

      addChild(track)
      addChild(crop)

      isAccessibilityElement = true
      accessibilityTraits = .none

      layoutMask(revealing: 0)
    }

  @available(*, unavailable)
  public required init?(coder aDecoder: NSCoder) {
    fatalError("init(coder:) has not been implemented")
  }

  // MARK: - API

  /// Set how full the bar is. Values outside `0...1` are clamped.
  ///
  /// `progress` reports the new value immediately whether or not the change is
  /// animated — the animation is how the bar catches up, not what the bar
  /// currently means.
  public func setProgress(_ value: CGFloat, animated: Bool = false) {
    let clamped = clamp(value, min: 0, max: 1)
    guard clamped != progress else { return }

    progress = clamped
    let width = fillSize.width * clamped

    mask.removeAction(forKey: Self.revealActionKey)
    guard animated, animationDuration > 0 else {
      layoutMask(revealing: width)
      return
    }
    mask.run(
      .resize(toWidth: width, duration: animationDuration), withKey: Self.revealActionKey)
  }

  // MARK: - Accessibility

  /// Stable handle for UI automation. `SKNode` does not adopt
  /// `UIAccessibilityIdentification`, so without this property the bar can only
  /// be addressed by its localized label.
  public var accessibilityIdentifier: String?

  public override var accessibilityFrame: CGRect {
    get {
      screenRect(
        of: CGRect(
          x: -contentSize.width / 2,
          y: -contentSize.height / 2,
          width: contentSize.width,
          height: contentSize.height)) ?? .zero
    }
    set { super.accessibilityFrame = newValue }
  }

  /// Read out as a percentage: "0.35" is a number, "35%" is a progress
  /// readout.
  public override var accessibilityValue: String? {
    get { "\(Int((progress * 100).rounded()))%" }
    set { super.accessibilityValue = newValue }
  }

  // MARK: - Test seam

  /// How much of the fill the crop mask is currently letting through.
  ///
  /// Not the same as `progress * fillWidth` during an animated change — which
  /// is the point of reading it: it is what the player can see, rather than
  /// what the bar has been told.
  var revealedWidth: CGFloat { mask.size.width }

  /// The fill's full length: the bar's width less `fillInset` at each end.
  var fillWidth: CGFloat { fillSize.width }

  /// Whether a reveal is in flight. The action runs on the crop mask, not on
  /// the bar, so `hasActions` on the node itself never sees it.
  var isRevealAnimating: Bool { mask.action(forKey: Self.revealActionKey) != nil }

  // MARK: - Private

  private var contentSize: CGSize
  private var fillSize: CGSize
  private let fillInset: CGFloat
  private let track: NineSliceNode
  private let fill: NineSliceNode
  private let crop: SKCropNode
  private let mask: SKSpriteNode

  private static let revealActionKey = "ModaalSpriteKitSupport.ProgressBarNode.reveal"

  private func layoutMask(revealing width: CGFloat) {
    mask.size = CGSize(width: width, height: fillSize.height)
  }
}
