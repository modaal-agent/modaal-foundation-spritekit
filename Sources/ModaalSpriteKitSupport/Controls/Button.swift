// Copyright (c) 2026 Modaal.dev
// Licensed under the MIT License. See LICENSE file for details.

import Combine
import SpriteKit
import ModaalSpriteKitUtils
import UIKit

/// A tappable sprite.
///
/// SpriteKit has no button, so every game grows one. This is that one, with
/// the parts that are easy to get wrong already handled:
///
/// - **One finger at a time.** The touch that started the press is tracked by
///   identity, so a second finger landing elsewhere cannot cancel or trigger
///   it. `touches.first` — the obvious spelling — does exactly that.
/// - **A hit area independent of the artwork.** `touchBounds` defaults to the
///   sprite's frame and can be widened, so a small glyph still gets a
///   finger-sized target without a transparent border in the asset.
/// - **Re-entry.** Dragging off the button un-highlights it, dragging back
///   re-highlights, and only lifting inside fires the action — the platform
///   behaviour people expect from every other button they have ever used.
///
/// Set `isUserInteractionEnabled` on ancestors as usual; this node sets its
/// own.
public final class Button: SKSpriteNode {

  public enum State {
    case normal
    case highlighted
    case disabled
  }

  public enum ResizeMode: Equatable {
    /// The button does not change size when pressed.
    case none
    /// The button scales to `scale` while pressed.
    case onHighlight(scale: CGFloat)
  }

  // MARK: - Configuration

  /// Run when a touch lifts inside `touchBounds`.
  public var action: (() -> Void)?

  /// Hit area in the button's own coordinates.
  ///
  /// `nil` uses the sprite's own frame. Set a larger rect to give small
  /// artwork a comfortable target.
  public var touchBounds: CGRect?

  /// A sprite behind the button that can be hidden while pressed, for the
  /// classic "the button sank into the page" look.
  public var backgroundShadow: SKSpriteNode?

  /// Whether pressing hides `backgroundShadow`.
  public var hidesShadowOnHighlighted = false

  /// How the button reacts to being pressed.
  public var resizeMode: ResizeMode = .none

  /// Duration of the press/release scale animation.
  public var animationDuration: TimeInterval = 0.25

  // MARK: - State

  public private(set) var state: State = .normal {
    didSet {
      guard state != oldValue else { return }
      applyState()
      stateSubject.send(state)
    }
  }

  /// State changes, for callers that drive other chrome from the press.
  public var statePublisher: AnyPublisher<State, Never> {
    stateSubject.eraseToAnyPublisher()
  }

  public var isEnabled: Bool {
    get { state != .disabled }
    set { state = newValue ? .normal : .disabled }
  }

  // MARK: - Init

  public init(texture: SKTexture?, size: CGSize, action: (() -> Void)? = nil) {
    self.action = action

    super.init(texture: nil, color: .clear, size: size)

    isUserInteractionEnabled = true
    textures[.normal] = texture

    content.texture = texture
    content.size = size
    addChild(content)
  }

  @available(*, unavailable)
  public required init?(coder aDecoder: NSCoder) {
    fatalError("init(coder:) has not been implemented")
  }

  // MARK: - API

  /// Artwork for one state. States with no texture fall back to `.normal`.
  public func setTexture(_ texture: SKTexture?, forState state: State) {
    textures[state] = texture

    guard self.state == state else { return }
    applyState()
  }

  /// Resize the artwork without changing the node's declared `size`.
  public func setContentSize(_ size: CGSize) {
    content.size = size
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
  // Split out from the `touches…` overrides so the press state machine can be
  // driven directly: `UITouch` locations cannot be set, and the SpriteKit
  // `location(in:)` overload lives in an Objective-C category that Swift
  // cannot override in a test double.

  func pressBegan(touch: UITouch, at location: CGPoint) {
    guard state != .disabled, trackedTouch == nil else { return }
    guard hitRect.contains(location) else { return }

    trackedTouch = touch
    state = .highlighted
  }

  func pressMoved(touch: UITouch, to location: CGPoint) {
    guard state != .disabled, touch === trackedTouch else { return }

    state = hitRect.contains(location) ? .highlighted : .normal
  }

  func pressEnded(touch: UITouch, at location: CGPoint) {
    guard touch === trackedTouch else { return }
    trackedTouch = nil

    guard state != .disabled else { return }

    let isInside = hitRect.contains(location)
    state = .normal

    guard isInside else { return }
    action?()
  }

  func pressCancelled(touch: UITouch) {
    guard touch === trackedTouch else { return }
    trackedTouch = nil

    guard state != .disabled else { return }
    state = .normal
  }

  // MARK: - Private

  private let content = SKSpriteNode()
  private let stateSubject = PassthroughSubject<State, Never>()
  private var textures = [State: SKTexture?]()
  private var trackedTouch: UITouch?

  /// The hit area actually used: the configured bounds, or the sprite's frame
  /// in its own coordinate space.
  private var hitRect: CGRect {
    touchBounds ?? CGRect(origin: (anchorPoint * -1) * size, size: size)
  }

  private func applyState() {
    // Double optional on purpose: a missing entry means "no artwork for this
    // state, use the normal one", while an entry holding nil means "this state
    // is deliberately blank".
    if let texture = textures[state] {
      content.texture = texture
    } else if let fallback = textures[.normal] {
      content.texture = fallback
    }

    backgroundShadow?.isHidden = hidesShadowOnHighlighted && state == .highlighted

    let target: CGFloat
    switch (resizeMode, state) {
    case (.onHighlight(let scale), .highlighted):
      target = scale
    default:
      target = 1
    }

    guard xScale != target || yScale != target else { return }
    removeAction(forKey: Self.scaleActionKey)
    run(.scale(to: target, duration: animationDuration), withKey: Self.scaleActionKey)
  }

  private static let scaleActionKey = "ModaalSpriteKitSupport.Button.scale"
}
