// Copyright (c) 2026 Modaal.dev
// Licensed under the MIT License. See LICENSE file for details.

import Combine
import ModaalSpriteKitUtils
import SpriteKit
import UIKit

/// A checkbox with an optional third state.
///
/// Touch handling is `Button`'s: one-finger tracking, `touchBounds` widening,
/// release inside the hit area to commit, re-entry after dragging out. The
/// control carries a value rather than firing an action, and the texture shows
/// which value.
///
/// The third state is opt-in: passing a `mixedTexture` makes the control
/// tri-state, for a "select all" row over a partially-selected list. A tap
/// cycles `unchecked ⇄ checked` and maps `mixed` to `checked`, so
/// `setState(.mixed)` is the only way into `mixed`.
///
/// There is no press highlight. The texture swaps on release, so the drawn
/// state changes only when the tap commits.
///
/// The control registers as an accessibility element with the `.button` trait,
/// gains `.selected` while checked, and reads its state as its
/// `accessibilityValue`. Those value strings are English, since this module has
/// no bundle to localize against; an app in another language assigns its own on
/// each change.
public final class CheckboxNode: SKSpriteNode, UIAccessibilityIdentification {

  public enum CheckState {
    case unchecked
    case checked
    /// Neither checked nor unchecked. Reachable only through
    /// `setState(.mixed)`, called by code that knows the underlying collection
    /// is partly selected.
    case mixed
  }

  // MARK: - Configuration

  /// Hit area in the checkbox's own coordinates.
  ///
  /// `nil` uses the node's `size`. Artwork smaller than the 44 pt minimum
  /// target needs this widened, rather than the texture padded with transparent
  /// pixels.
  ///
  /// The area is a clear node inside the box, at the box's own depth, so
  /// `calculateAccumulatedFrame()` includes it.
  public var touchBounds: CGRect? {
    didSet { touchArea.cover(touchBounds, of: self) }
  }

  // MARK: - State

  public private(set) var state: CheckState = .unchecked

  /// State changes, for callers that drive a label or a stored setting from the
  /// box.
  ///
  /// Emits the current state on subscribe, so one sink both seeds and updates.
  /// A quiet `setState` reaches later subscribers through that replay without
  /// sending to current ones — the same reason `Slider.valuePublisher` is built
  /// this way rather than from a `CurrentValueSubject`.
  public var statePublisher: AnyPublisher<CheckState, Never> {
    Deferred { [weak self] () -> AnyPublisher<CheckState, Never> in
      guard let self else { return Empty().eraseToAnyPublisher() }
      return Just(self.state).append(self.changeSubject).eraseToAnyPublisher()
    }
    .eraseToAnyPublisher()
  }

  public var isEnabled: Bool = true {
    didSet {
      guard isEnabled != oldValue else { return }
      if !isEnabled { trackedTouch = nil }
      applyEnabled()
    }
  }

  // MARK: - Init

  /// - Parameters:
  ///   - uncheckedTexture: Artwork for `.unchecked`.
  ///   - checkedTexture: Artwork for `.checked`.
  ///   - mixedTexture: Artwork for `.mixed`. `nil` makes the control two-state;
  ///     `setState(.mixed)` then draws the unchecked artwork, so a caller that
  ///     wants the third state must supply its picture.
  ///   - size: The drawn size, and the default hit area.
  public init(
    uncheckedTexture: SKTexture,
    checkedTexture: SKTexture,
    mixedTexture: SKTexture? = nil,
    size: CGSize) {
      self.uncheckedTexture = uncheckedTexture
      self.checkedTexture = checkedTexture
      self.mixedTexture = mixedTexture

      super.init(texture: uncheckedTexture, color: .clear, size: size)

      isUserInteractionEnabled = true

      // Nothing SpriteKit draws is visible to VoiceOver or to UI automation
      // unless the node says so — see `Button`.
      isAccessibilityElement = true
      accessibilityTraits = .button
    }

  @available(*, unavailable)
  public required init?(coder aDecoder: NSCoder) {
    fatalError("init(coder:) has not been implemented")
  }

  // MARK: - API

  /// Set the state programmatically.
  ///
  /// `notify` defaults to `false` so a settings panel can seed the box from
  /// stored state without the change echoing back into the store that supplied
  /// it.
  public func setState(_ newState: CheckState, notify: Bool = false) {
    guard newState != state else { return }

    state = newState
    applyState()
    if notify {
      changeSubject.send(newState)
    }
  }

  // MARK: - Accessibility

  /// Stable handle for UI automation. `SKNode` does not adopt
  /// `UIAccessibilityIdentification`, so without this property a control can
  /// only be addressed by its localized label.
  public var accessibilityIdentifier: String?

  /// The hit area in screen coordinates: `touchBounds` if set, not the
  /// artwork's bounds, so VoiceOver's element covers the same area a finger
  /// activates.
  public override var accessibilityFrame: CGRect {
    get { screenRect(of: hitRect) ?? .zero }
    set { super.accessibilityFrame = newValue }
  }

  /// `true` while the box is disabled, so a label inside goes with it. See
  /// `Button`.
  public override var accessibilityElementsHidden: Bool {
    get { !isEnabled || super.accessibilityElementsHidden }
    set { super.accessibilityElementsHidden = newValue }
  }

  /// The value that was assigned, or else the state in English.
  public override var accessibilityValue: String? {
    get {
      if let assignedAccessibilityValue { return assignedAccessibilityValue }
      switch state {
      case .unchecked: return "unchecked"
      case .checked: return "checked"
      case .mixed: return "mixed"
      }
    }
    set { assignedAccessibilityValue = newValue }
  }

  /// A VoiceOver activation is a tap: same cycle, same notification.
  public override func accessibilityActivate() -> Bool {
    guard isEnabled else { return false }
    toggle()
    return true
  }

  // MARK: - Touches

  public override func touchesBegan(_ touches: Set<UITouch>, with event: UIEvent?) {
    super.touchesBegan(touches, with: event)

    for touch in touches {
      pressBegan(touch: touch, at: touch.location(in: self))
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
    guard isEnabled, trackedTouch == nil else { return }
    guard hitRect.contains(location) else { return }

    trackedTouch = touch
  }

  func pressEnded(touch: UITouch, at location: CGPoint) {
    guard touch === trackedTouch else { return }
    trackedTouch = nil

    guard isEnabled, hitRect.contains(location) else { return }
    toggle()
  }

  func pressCancelled(touch: UITouch) {
    guard touch === trackedTouch else { return }
    trackedTouch = nil
  }

  // MARK: - Private

  // Internal rather than private: the spec asserts which of the three is drawn
  // in each state, and three distinct textures are the only way to tell. Not
  // part of the public API.
  let uncheckedTexture: SKTexture
  let checkedTexture: SKTexture
  let mixedTexture: SKTexture?

  private let changeSubject = PassthroughSubject<CheckState, Never>()
  private let touchArea = TouchAreaNode()
  private var assignedAccessibilityValue: String?
  private var trackedTouch: UITouch?

  private var hitRect: CGRect {
    touchBounds ?? CGRect(origin: (anchorPoint * -1) * size, size: size)
  }

  /// What a tap does. `mixed` resolves to `checked` rather than cycling on to
  /// `unchecked`, so tapping a partly-selected row selects all of it.
  private func toggle() {
    setState(state == .checked ? .unchecked : .checked, notify: true)
  }

  private func applyState() {
    switch state {
    case .unchecked:
      texture = uncheckedTexture
    case .checked:
      texture = checkedTexture
    case .mixed:
      // A two-state control asked for `mixed` draws the unchecked artwork.
      // `state` and `accessibilityValue` still report `mixed`; the checked
      // texture would contradict them.
      texture = mixedTexture ?? uncheckedTexture
    }

    if state == .checked {
      accessibilityTraits.insert(.selected)
    } else {
      accessibilityTraits.remove(.selected)
    }
  }

  private func applyEnabled() {
    // Assigned rather than answered from an overridden getter, and the cached
    // element list invalidated on the enabled/disabled edge. See `Button`.
    if isAccessibilityElement != isEnabled {
      isAccessibilityElement = isEnabled
      UIAccessibility.post(notification: .layoutChanged, argument: nil)
    }

    alpha = isEnabled ? 1 : Self.disabledAlpha
  }

  /// A disabled box dims its current artwork rather than swapping texture: the
  /// caller supplies two or three textures, none of them a disabled state.
  private static let disabledAlpha: CGFloat = 0.4
}
