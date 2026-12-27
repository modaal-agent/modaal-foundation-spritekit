// Copyright (c) 2026 Modaal.dev
// Licensed under the MIT License. See LICENSE file for details.

import Combine
import ModaalSpriteKitUtils
import SpriteKit
import UIKit

/// A draggable value control.
///
/// SpriteKit ships no slider type. This one is built the way `Button` is, and
/// handles the same four things:
///
/// - **One finger at a time.** The touch that began the drag is tracked by
///   identity, so a second finger landing elsewhere cannot steal or cancel it.
/// - **A hit area independent of the artwork.** `trackHeight` is the drawn
///   track's thickness, typically well under the 44 pt minimum target, so the
///   touch strip is the node's own `size` instead. `touchBounds` widens it
///   further.
/// - **Tap-to-jump.** Touching anywhere on the strip moves the thumb there and
///   begins a drag, rather than requiring the player to find the thumb first.
/// - **Cancellation.** An incoming call cancels touches; a slider that only
///   handles `touchesEnded` leaves the thumb stuck to a finger that is gone.
///
/// The value is continuous over `0...1` and emits **while dragging**, not on
/// release: a volume slider that only commits on lift cannot be heard being
/// adjusted.
///
/// It draws itself either from three colours or from artwork — `init(size:
/// trackHeight:thumbDiameter:trackColor:fillColor:thumbColor:value:)` and
/// `init(size:trackTexture:trackCapInsets:trackHeight:fill:thumbTexture:
/// thumbSize:value:)`. Only the nodes differ: the touch handling, the value,
/// the publisher and the accessibility are the same code either way. The
/// textured track and fill are each a `NineSliceNode` and the fill is revealed
/// by a crop mask, for the reason `ProgressBarNode` gives — scaling the fill
/// sprite to the value instead would squash its left cap as the slider empties.
///
/// The slider registers as an `.adjustable` accessibility element, so VoiceOver
/// swipes increment and decrement it. The caller supplies what only it knows:
/// `accessibilityLabel` (the localized name) and `accessibilityIdentifier`
/// (the stable automation handle).
///
/// An `SKSpriteNode` rather than a bare `SKNode`, deliberately: touch delivery
/// hit-tests a node's own frame, and a plain `SKNode`'s frame is empty, so it
/// would never receive a touch at all.
public final class Slider: SKSpriteNode, UIAccessibilityIdentification {

  public enum State {
    case normal
    case dragging
    case disabled
  }

  /// The filled part of a texture-backed track — the part left of the thumb.
  ///
  /// A struct rather than three parameters with defaults because the three
  /// travel together: a texture with no inset and no cap insets is a
  /// combination the caller has to spell out anyway, while "no fill at all" is
  /// one `nil`. Slider artwork often ships as a track and a thumb only, which
  /// is why the fill is optional at all.
  public struct Fill {

    /// Artwork for the filled part, stretched by `capInsets`.
    public let texture: SKTexture

    /// Which parts of `texture` keep their natural size, in points of that
    /// texture. A horizontal strip with rounded ends holds `left` and `right`
    /// only.
    public let capInsets: UIEdgeInsets

    /// How far inside the drawn track the fill sits, on every side.
    ///
    /// Applied to the track's height as well as its length, so a fill drawn
    /// inside a track's border keeps that border visible at every value, and
    /// re-lays correctly when a layout pass changes `trackHeight`.
    public let inset: CGFloat

    public init(texture: SKTexture, capInsets: UIEdgeInsets, inset: CGFloat = 0) {
      self.texture = texture
      self.capInsets = capInsets
      self.inset = inset
    }
  }

  // MARK: - Configuration

  /// Hit area in the slider's own coordinates. `nil` uses the node's `size`.
  ///
  /// The area is a clear node inside the slider, at the slider's own depth, so
  /// `calculateAccumulatedFrame()` includes it.
  public var touchBounds: CGRect? {
    didSet { touchArea.cover(touchBounds, of: self) }
  }

  // MARK: - State

  public private(set) var state: State = .normal {
    didSet {
      guard state != oldValue else { return }
      applyState()
    }
  }

  public var isEnabled: Bool {
    get { state != .disabled }
    set {
      guard newValue != isEnabled else { return }
      if !newValue { trackedTouch = nil }
      state = newValue ? .normal : .disabled
    }
  }

  /// The current value, `0...1`.
  public private(set) var value: CGFloat

  /// Value changes, including every intermediate value during a drag.
  ///
  /// Emits the current value on subscribe, so a caller can drive its own
  /// chrome from one sink rather than seeding it separately. A quiet
  /// `setValue` reaches later subscribers through that replay without sending
  /// an event to current ones — which is why this is not a
  /// `CurrentValueSubject`: assigning its `value` is documented as equivalent
  /// to `send(_:)`, so it has no quiet path.
  public var valuePublisher: AnyPublisher<CGFloat, Never> {
    Deferred { [weak self] () -> AnyPublisher<CGFloat, Never> in
      guard let self else { return Empty().eraseToAnyPublisher() }
      return Just(self.value).append(self.changeSubject).eraseToAnyPublisher()
    }
    .eraseToAnyPublisher()
  }

  // MARK: - Init

  /// - Parameters:
  ///   - size: The interactive strip. Its height is the touch target, not the
  ///     drawn track thickness.
  ///   - trackHeight: Thickness of the drawn track.
  ///   - thumbDiameter: Diameter of the drawn thumb.
  ///   - trackColor: The unfilled part of the track.
  ///   - fillColor: The part of the track left of the thumb.
  ///   - thumbColor: The thumb.
  ///   - value: Initial value, clamped to `0...1`.
  ///
  /// Colours are parameters rather than tokens because this module knows
  /// nothing about the app's theme — the caller resolves `sliderTrack`,
  /// `sliderFill` and `sliderThumb` and passes the results in, exactly as it
  /// does for `Button`.
  public init(
    size: CGSize,
    trackHeight: CGFloat,
    thumbDiameter: CGFloat,
    trackColor: UIColor,
    fillColor: UIColor,
    thumbColor: UIColor,
    value: CGFloat = 0) {
      self.trackHeight = trackHeight
      self.thumbSize = CGSize(width: thumbDiameter, height: thumbDiameter)
      self.value = clamp(value, min: 0, max: 1)

      let track = SKShapeNode()
      track.fillColor = trackColor
      track.strokeColor = .clear

      let fill = SKShapeNode()
      fill.fillColor = fillColor
      fill.strokeColor = .clear

      let thumb = SKShapeNode()
      thumb.fillColor = thumbColor
      thumb.strokeColor = .clear

      chrome = .colors(track: track, fill: fill, thumb: thumb)

      super.init(texture: nil, color: .clear, size: size)

      configureAsControl()
      addLayers([track, fill, thumb])
      layoutContents()
    }

  /// - Parameters:
  ///   - size: The interactive strip. Its height is the touch target, not the
  ///     drawn track thickness.
  ///   - trackTexture: Artwork for the whole track, stretched by
  ///     `trackCapInsets`.
  ///   - trackCapInsets: Which parts of `trackTexture` keep their natural size,
  ///     in points of that texture. A strip with round ends holds `left` and
  ///     `right`. Those ends stay round only while `trackHeight` matches the
  ///     artwork's own height: nothing is held on the vertical axis, so a
  ///     shorter `trackHeight` squashes the whole texture into it.
  ///   - trackHeight: The height the track is drawn at.
  ///   - fill: The filled part, or `nil` for artwork that has none.
  ///   - thumbTexture: Artwork for the thumb.
  ///   - thumbSize: The size the thumb is drawn at. Its **width** is what the
  ///     travel is inset by, so the thumb never hangs off either end.
  ///   - value: Initial value, clamped to `0...1`.
  ///
  /// Textures are parameters for the same reason the colours are: this module
  /// resolves nothing from the app's atlas, so the caller looks each frame up
  /// and passes it in.
  public init(
    size: CGSize,
    trackTexture: SKTexture,
    trackCapInsets: UIEdgeInsets,
    trackHeight: CGFloat,
    fill: Fill? = nil,
    thumbTexture: SKTexture,
    thumbSize: CGSize,
    value: CGFloat = 0) {
      self.trackHeight = trackHeight
      self.thumbSize = thumbSize
      self.value = clamp(value, min: 0, max: 1)

      let track = NineSliceNode(
        texture: trackTexture,
        capInsets: trackCapInsets,
        size: CGSize(width: size.width, height: trackHeight))

      let fillLayer = fill.map { fill -> FillLayer in
        let node = NineSliceNode(
          texture: fill.texture,
          capInsets: fill.capInsets,
          size: CGSize(
            width: max(0, size.width - fill.inset * 2),
            height: max(0, trackHeight - fill.inset * 2)))

        // The mask grows rightwards from the fill's left edge, so its anchor is
        // its own left edge rather than its centre.
        let mask = SKSpriteNode(color: .white, size: .zero)
        mask.anchorPoint = CGPoint(x: 0, y: 0.5)

        let crop = SKCropNode()
        crop.maskNode = mask
        crop.addChild(node)

        return FillLayer(node: node, crop: crop, mask: mask, inset: fill.inset)
      }

      let thumb = SKSpriteNode(texture: thumbTexture, size: thumbSize)

      chrome = .textures(track: track, fill: fillLayer, thumb: thumb)

      super.init(texture: nil, color: .clear, size: size)

      configureAsControl()
      addLayers([track, fillLayer?.crop, thumb].compactMap { $0 })
      layoutContents()
    }

  @available(*, unavailable)
  public required init?(coder aDecoder: NSCoder) {
    fatalError("init(coder:) has not been implemented")
  }

  // MARK: - API

  /// Set the value programmatically.
  ///
  /// `notify` defaults to `false` so a panel can seed the thumb from stored
  /// state without the change echoing back into the service that stored it.
  public func setValue(_ newValue: CGFloat, notify: Bool = false) {
    let clamped = clamp(newValue, min: 0, max: 1)
    guard clamped != value else { return }

    value = clamped
    if notify {
      changeSubject.send(clamped)
    }
    layoutContents()
  }

  /// Resize the control from a layout pass.
  ///
  /// Re-sizes the existing nodes rather than rebuilding them, so running the
  /// layout pass twice — which happens on every rotation and safe-area
  /// change — leaves the same node tree.
  public func setContentSize(_ newSize: CGSize, trackHeight: CGFloat, thumbDiameter: CGFloat) {
    setContentSize(
      newSize,
      trackHeight: trackHeight,
      thumbSize: CGSize(width: thumbDiameter, height: thumbDiameter))
  }

  /// Resize a slider whose thumb is not square, which artwork often is not.
  ///
  /// A texture-backed fill re-derives its own size from `trackHeight` and the
  /// inset it was built with, so a layout pass never has to restate it.
  public func setContentSize(_ newSize: CGSize, trackHeight: CGFloat, thumbSize: CGSize) {
    size = newSize
    self.trackHeight = trackHeight
    self.thumbSize = thumbSize
    layoutContents()
  }

  // MARK: - Touches

  public override func touchesBegan(_ touches: Set<UITouch>, with event: UIEvent?) {
    super.touchesBegan(touches, with: event)

    for touch in touches {
      pressBegan(touch: touch, at: touch.location(in: self))
    }
  }

  public override func touchesMoved(_ touches: Set<UITouch>, with event: UIEvent?) {
    super.touchesMoved(touches, with: event)

    for touch in touches {
      pressMoved(touch: touch, to: touch.location(in: self))
    }
  }

  public override func touchesEnded(_ touches: Set<UITouch>, with event: UIEvent?) {
    super.touchesEnded(touches, with: event)

    for touch in touches {
      pressEnded(touch: touch, at: touch.location(in: self))
    }
  }

  public override func touchesCancelled(_ touches: Set<UITouch>, with event: UIEvent?) {
    super.touchesCancelled(touches, with: event)

    for touch in touches {
      pressCancelled(touch: touch)
    }
  }

  // MARK: - Press handling
  //
  // Split out from the `touches…` overrides for the same reason `Button` does
  // it: `UITouch` locations cannot be set, so the state machine has to be
  // drivable directly for a test to reach it.

  func pressBegan(touch: UITouch, at location: CGPoint) {
    guard state != .disabled, trackedTouch == nil else { return }
    guard hitRect.contains(location) else { return }

    trackedTouch = touch
    state = .dragging
    // Jump to the touch rather than waiting for the finger to reach the thumb,
    // so a tap anywhere on the strip sets the value. The thumb is 26 pt wide
    // and the strip is the full control width.
    commitValue(forX: location.x)
  }

  func pressMoved(touch: UITouch, to location: CGPoint) {
    guard state != .disabled, touch === trackedTouch else { return }

    // Deliberately no `hitRect` check: once the drag has begun only the x axis
    // is read, so a finger that wanders above or below the strip keeps
    // adjusting the value, as `UISlider` does.
    commitValue(forX: location.x)
  }

  func pressEnded(touch: UITouch, at location: CGPoint) {
    guard touch === trackedTouch else { return }
    trackedTouch = nil

    guard state != .disabled else { return }
    commitValue(forX: location.x)
    state = .normal
  }

  func pressCancelled(touch: UITouch) {
    guard touch === trackedTouch else { return }
    trackedTouch = nil

    guard state != .disabled else { return }
    state = .normal
  }

  // MARK: - Accessibility

  /// Stable handle for UI automation. `SKNode` does not adopt
  /// `UIAccessibilityIdentification`, so without this property a control can
  /// only be addressed by its localized label — which changes with every copy
  /// edit and every language.
  public var accessibilityIdentifier: String?

  /// The touch strip, in screen coordinates: the whole control rather than the
  /// thumb, so the reported frame is the area a touch is accepted in.
  public override var accessibilityFrame: CGRect {
    get { screenRect(of: hitRect) ?? .zero }
    set { super.accessibilityFrame = newValue }
  }

  /// `true` while the slider is disabled, so a label inside goes with it. See
  /// `Button`.
  public override var accessibilityElementsHidden: Bool {
    get { state == .disabled || super.accessibilityElementsHidden }
    set { super.accessibilityElementsHidden = newValue }
  }

  /// Read out as a rounded percentage rather than as the raw `0...1` value, so
  /// VoiceOver announces "35%" instead of "0.35". An app with a unit of its own
  /// assigns its text on each change.
  public override var accessibilityValue: String? {
    get { assignedAccessibilityValue ?? "\(Int((value * 100).rounded()))%" }
    set { assignedAccessibilityValue = newValue }
  }

  public override func accessibilityIncrement() {
    setValue(value + Self.accessibilityStep, notify: true)
  }

  public override func accessibilityDecrement() {
    setValue(value - Self.accessibilityStep, notify: true)
  }

  /// One VoiceOver swipe moves a tenth of the range — the same granularity
  /// `UISlider` uses by default.
  private static let accessibilityStep: CGFloat = 0.1

  // MARK: - Test seam

  /// The thumb node: an `SKShapeNode` when the slider was built from colours,
  /// an `SKSpriteNode` when it was built from textures. Also what the drag
  /// scale runs on.
  var thumbNode: SKNode {
    switch chrome {
    case .colors(_, _, let thumb): return thumb
    case .textures(_, _, let thumb): return thumb
    }
  }

  /// The size the track artwork is drawn at: the strip's width by the *track*
  /// height, not the strip's height, which is the touch target. Zero for a
  /// colour-drawn slider, whose track is a path rather than a sized node.
  var trackDrawnSize: CGSize {
    guard case .textures(let track, _, _) = chrome else { return .zero }
    return track.size
  }

  /// The fill's full length: the strip's width less the fill inset at each end.
  /// Zero for a slider with no texture-backed fill.
  var fillWidth: CGFloat {
    guard case .textures(_, .some(let fill), _) = chrome else { return 0 }
    return max(0, size.width - fill.inset * 2)
  }

  /// How much of a texture-backed fill the crop mask is letting through.
  var revealedFillWidth: CGFloat {
    guard case .textures(_, .some(let fill), _) = chrome else { return 0 }
    return fill.mask.size.width
  }

  // MARK: - Private

  /// The nodes a slider draws itself with.
  ///
  /// Both cases carry a track, an optional fill and a thumb, and both are laid
  /// out from the same numbers, so `layoutContents()` computes the geometry
  /// once and only the assignment differs.
  private enum Chrome {
    case colors(track: SKShapeNode, fill: SKShapeNode, thumb: SKShapeNode)
    case textures(track: NineSliceNode, fill: FillLayer?, thumb: SKSpriteNode)
  }

  /// What a texture-backed fill needs: the stretched artwork, the crop node
  /// that reveals it, and the mask that grows from the artwork's left edge.
  private struct FillLayer {
    let node: NineSliceNode
    let crop: SKCropNode
    let mask: SKSpriteNode
    let inset: CGFloat
  }

  private let chrome: Chrome
  private let changeSubject = PassthroughSubject<CGFloat, Never>()
  private let touchArea = TouchAreaNode()
  private var assignedAccessibilityValue: String?
  private var trackHeight: CGFloat
  private var thumbSize: CGSize
  private var trackedTouch: UITouch?

  private var hitRect: CGRect {
    touchBounds ?? CGRect(origin: (anchorPoint * -1) * size, size: size)
  }

  /// The x range the thumb's centre may occupy — inset by half a thumb so it
  /// never hangs off either end.
  private var travel: (minX: CGFloat, width: CGFloat) {
    let minX = -size.width / 2 + thumbSize.width / 2
    return (minX, max(0, size.width - thumbSize.width))
  }

  /// Nothing SpriteKit draws is visible to VoiceOver or to UI automation unless
  /// the node says so. `.adjustable` is what gives the control increment /
  /// decrement rather than a single activation.
  private func configureAsControl() {
    isUserInteractionEnabled = true
    isAccessibilityElement = true
    accessibilityTraits = .adjustable
  }

  /// Add the layers back to front, so the fill covers the track and the thumb
  /// covers both whichever backing built them.
  private func addLayers(_ layers: [SKNode]) {
    for (index, layer) in layers.enumerated() {
      layer.zPosition = CGFloat(index)
      addChild(layer)
    }
  }

  private func commitValue(forX x: CGFloat) {
    let (minX, width) = travel
    guard width > 0 else { return }

    let newValue = clamp((x - minX) / width, min: 0, max: 1)
    guard newValue != value else { return }

    value = newValue
    changeSubject.send(newValue)
    layoutContents()
  }

  /// Both backings fill up to the thumb's *centre* rather than to
  /// `value * width`, so the filled part meets the thumb at every value
  /// instead of trailing it by half a thumb at the top of the range.
  private func layoutContents() {
    let (minX, width) = travel
    let thumbX = minX + width * value
    let halfWidth = size.width / 2

    switch chrome {
    case .colors(let track, let fill, let thumb):
      track.path = Self.capsulePath(from: -halfWidth, to: halfWidth, height: trackHeight)
      fill.path = Self.capsulePath(from: -halfWidth, to: thumbX, height: trackHeight)
      thumb.path = CGPath(
        ellipseIn: CGRect(
          x: -thumbSize.width / 2, y: -thumbSize.height / 2,
          width: thumbSize.width, height: thumbSize.height),
        transform: nil)
      thumb.position = CGPoint(x: thumbX, y: 0)

    case .textures(let track, let fill, let thumb):
      track.size = CGSize(width: size.width, height: trackHeight)

      if let fill {
        let fillSize = CGSize(
          width: max(0, size.width - fill.inset * 2),
          height: max(0, trackHeight - fill.inset * 2))
        fill.node.size = fillSize
        fill.mask.position = CGPoint(x: -fillSize.width / 2, y: 0)
        fill.mask.size = CGSize(
          width: clamp(thumbX + fillSize.width / 2, min: 0, max: fillSize.width),
          height: fillSize.height)
      }

      thumb.size = thumbSize
      thumb.position = CGPoint(x: thumbX, y: 0)
    }
  }

  private func applyState() {
    // Assigned rather than answered from an overridden getter, and the cached
    // element list invalidated on the enabled/disabled edge. See `Button`.
    let isNowAccessible = state != .disabled
    if isAccessibilityElement != isNowAccessible {
      isAccessibilityElement = isNowAccessible
      UIAccessibility.post(notification: .layoutChanged, argument: nil)
    }

    let thumb = thumbNode
    let target: CGFloat = state == .dragging ? Self.draggingThumbScale : 1
    guard thumb.xScale != target else { return }

    thumb.removeAction(forKey: Self.thumbScaleActionKey)
    thumb.run(.scale(to: target, duration: Self.thumbScaleDuration),
              withKey: Self.thumbScaleActionKey)
  }

  private static let draggingThumbScale: CGFloat = 1.25
  private static let thumbScaleDuration: TimeInterval = 0.12
  private static let thumbScaleActionKey = "ModaalSpriteKitSupport.Slider.thumbScale"

  /// A horizontal capsule from `from` to `to`. Degenerate spans collapse to an
  /// empty path rather than an inverted rect.
  private static func capsulePath(from: CGFloat, to: CGFloat, height: CGFloat) -> CGPath? {
    let width = to - from
    guard width > 0, height > 0 else { return nil }

    return CGPath(
      roundedRect: CGRect(x: from, y: -height / 2, width: width, height: height),
      cornerWidth: min(height / 2, width / 2),
      cornerHeight: height / 2,
      transform: nil)
  }
}
