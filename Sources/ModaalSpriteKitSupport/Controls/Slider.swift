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

  // MARK: - Configuration

  /// Hit area in the slider's own coordinates. `nil` uses the node's `size`.
  public var touchBounds: CGRect?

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
      self.thumbDiameter = thumbDiameter
      self.value = clamp(value, min: 0, max: 1)

      super.init(texture: nil, color: .clear, size: size)

      isUserInteractionEnabled = true

      // Nothing SpriteKit draws is visible to VoiceOver or to UI automation
      // unless the node says so. `.adjustable` is what gives the control
      // increment / decrement rather than a single activation.
      isAccessibilityElement = true
      accessibilityTraits = .adjustable

      track.fillColor = trackColor
      track.strokeColor = .clear
      track.zPosition = 0
      addChild(track)

      fill.fillColor = fillColor
      fill.strokeColor = .clear
      fill.zPosition = 1
      addChild(fill)

      thumb.fillColor = thumbColor
      thumb.strokeColor = .clear
      thumb.zPosition = 2
      addChild(thumb)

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
    size = newSize
    self.trackHeight = trackHeight
    self.thumbDiameter = thumbDiameter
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

  /// Read out as a rounded percentage rather than as the raw `0...1` value, so
  /// VoiceOver announces "35%" instead of "0.35".
  public override var accessibilityValue: String? {
    get { "\(Int((value * 100).rounded()))%" }
    set { super.accessibilityValue = newValue }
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

  // MARK: - Private

  private let changeSubject = PassthroughSubject<CGFloat, Never>()
  private var trackHeight: CGFloat
  private var thumbDiameter: CGFloat
  private var trackedTouch: UITouch?

  private let track = SKShapeNode()
  private let fill = SKShapeNode()
  private let thumb = SKShapeNode()

  private var hitRect: CGRect {
    touchBounds ?? CGRect(origin: (anchorPoint * -1) * size, size: size)
  }

  /// The x range the thumb's centre may occupy — inset by half a thumb so it
  /// never hangs off either end.
  private var travel: (minX: CGFloat, width: CGFloat) {
    let minX = -size.width / 2 + thumbDiameter / 2
    return (minX, max(0, size.width - thumbDiameter))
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

  private func layoutContents() {
    let (minX, width) = travel
    let thumbX = minX + width * value

    track.path = Self.capsulePath(
      from: -size.width / 2, to: size.width / 2, height: trackHeight)
    fill.path = Self.capsulePath(
      from: -size.width / 2, to: thumbX, height: trackHeight)
    thumb.path = CGPath(
      ellipseIn: CGRect(
        x: -thumbDiameter / 2, y: -thumbDiameter / 2,
        width: thumbDiameter, height: thumbDiameter),
      transform: nil)
    thumb.position = CGPoint(x: thumbX, y: 0)
  }

  private func applyState() {
    // Assigned rather than answered from an overridden getter, and the cached
    // element list invalidated on the enabled/disabled edge. See `Button`.
    let isNowAccessible = state != .disabled
    if isAccessibilityElement != isNowAccessible {
      isAccessibilityElement = isNowAccessible
      UIAccessibility.post(notification: .layoutChanged, argument: nil)
    }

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
