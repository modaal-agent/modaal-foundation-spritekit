// Copyright (c) 2026 Modaal.dev
// Licensed under the MIT License. See LICENSE file for details.

import SpriteKit
import UIKit

/// The chrome around a modal panel: an input barrier, a dimmer, and the
/// slide-in that carries the panel onto the screen. It does four things:
///
/// - **Blocks touches behind it.** `barrier` is a sprite the size of
///   `coverSize` with `isUserInteractionEnabled` set. SpriteKit delivers a
///   touch to the frontmost interactive node containing the point, so the
///   barrier receives every touch inside the cover and the caller does not have
///   to disable and re-enable the nodes behind it.
/// - **Dims what is behind it.** The barrier is also the dimmer: it is drawn in
///   `dimColor`, 50% black by default.
/// - **Slides the panel in and out.** The panel starts at
///   `hiddenPanelPosition`, below the cover, and moves to this node's origin;
///   `dismiss` reverses the move.
/// - **Posts `.layoutChanged` on both edges.** iOS caches the accessibility
///   element list. Without a post when the panel appears and another once it is
///   gone, VoiceOver keeps offering the elements it collected before and focus
///   lands on a button behind the panel.
///
/// The panel's *contents* are the caller's. A title with two buttons is a
/// `NineSliceNode`, a `ThemedLabel` and two `Button`s composed at the call site
/// — about thirty lines, all of them styling decisions specific to one game.
/// `Examples/ControlsGallery` has that recipe on its Modal screen.
///
/// The cover is centred on this node's origin, so the node goes where the cover
/// should be centred: `overlay.position = CGPoint(x: scene.frame.midX, y:
/// scene.frame.midY)` covers a scene at either anchor point.
///
/// The node sets `accessibilityViewIsModal`. Whether SpriteKit's accessibility
/// container honours it on a device is unverified — it was not established in
/// the change that added this node, and a simulator unit test cannot answer it.
/// The `.layoutChanged` posts are verified and are what makes VoiceOver
/// re-collect its elements. A game that needs guaranteed containment should
/// also hide or remove the layer behind the modal.
public final class ModalOverlayNode: SKNode {

  /// Posts an accessibility notification.
  ///
  /// Injected so a test can pin *when* the notification is sent without
  /// observing the real one: `ModalOverlayNodeSpec` asserts one post on
  /// `present`, one after `dismiss` completes, and none in between.
  public typealias AccessibilityPosting = @MainActor (UIAccessibility.Notification) -> Void

  // MARK: - Configuration

  /// Called after the overlay has left the tree.
  public var onDismissed: (() -> Void)?

  /// Duration of the slide and the dimmer's fade.
  public var animationDuration: TimeInterval = 0.25

  /// The area the barrier covers.
  ///
  /// Assignable because a rotation changes it: a cover sized once at init no
  /// longer matches the scene after a resize, and the uncovered strip passes
  /// touches to the nodes behind it. Set it from the scene's layout pass
  /// alongside the node's position.
  public var coverSize: CGSize {
    didSet {
      guard coverSize != oldValue else { return }
      barrier.size = coverSize
      // A panel resting off screen is parked relative to the old cover, so it
      // has to be re-parked or it slides in from the wrong distance.
      if panel.position != .zero, !panel.hasActions() {
        panel.position = hiddenPanelPosition
      }
    }
  }

  // MARK: - Init

  /// - Parameters:
  ///   - coverSize: The area the barrier covers — the scene's size, normally.
  ///   - panel: The caller-composed content. Added as a child; positioned by
  ///     this node, so a panel whose content is centred on its own origin lands
  ///     centred on the cover.
  ///   - panelSize: Used for the slide geometry and for the background-tap
  ///     test. Taken as a parameter rather than measured, because a panel's
  ///     accumulated frame includes whatever a child animation happens to be
  ///     doing at the time.
  ///   - dimColor: The barrier's colour. Fully transparent gives an invisible
  ///     barrier, which is a legitimate configuration.
  ///   - dismissesOnBackgroundTap: Whether a tap outside the panel dismisses.
  ///     Off by default, so a confirmation the player has to answer is not
  ///     dismissed by a stray tap.
  ///   - postAccessibilityNotification: Where the `.layoutChanged` posts go.
  public init(
    coverSize: CGSize,
    panel: SKNode,
    panelSize: CGSize,
    dimColor: UIColor = UIColor(white: 0, alpha: 0.5),
    dismissesOnBackgroundTap: Bool = false,
    postAccessibilityNotification: @escaping AccessibilityPosting = {
      UIAccessibility.post(notification: $0, argument: nil)
    }) {
      self.panel = panel
      self.panelSize = panelSize
      self.coverSize = coverSize
      self.dismissesOnBackgroundTap = dismissesOnBackgroundTap
      self.postAccessibilityNotification = postAccessibilityNotification
      self.barrier = BarrierNode(color: dimColor, size: coverSize)

      super.init()

      barrier.zPosition = 0
      barrier.isUserInteractionEnabled = true
      addChild(barrier)

      panel.zPosition = 1
      addChild(panel)

      // Set whether or not SpriteKit's accessibility container honours it,
      // which is unverified — see the class note.
      accessibilityViewIsModal = true

      barrier.onTouchEnded = { [weak self] location in
        self?.barrierTouchEnded(at: location)
      }
    }

  @available(*, unavailable)
  public required init?(coder aDecoder: NSCoder) {
    fatalError("init(coder:) has not been implemented")
  }

  // MARK: - API

  /// Add the overlay to `parent` and bring the panel in.
  ///
  /// A second call while already presented does nothing, so a double-tapped
  /// button cannot stack two overlays.
  public func present(in parent: SKNode, animated: Bool = true) {
    guard self.parent == nil else { return }

    parent.addChild(self)

    if animated {
      barrier.alpha = 0
      panel.position = hiddenPanelPosition
      barrier.run(.fadeIn(withDuration: animationDuration))
      panel.run(slide(to: .zero))
    } else {
      barrier.alpha = 1
      panel.position = .zero
    }

    postAccessibilityNotification(.layoutChanged)
  }

  /// Take the panel back out and remove the overlay.
  ///
  /// `onDismissed` runs after the node has left the tree, so a caller that
  /// rebuilds its scene from that callback is not doing it while the overlay is
  /// still a child.
  public func dismiss(animated: Bool = true) {
    guard parent != nil, !isDismissing else { return }
    isDismissing = true

    guard animated else {
      finishDismissal()
      return
    }

    barrier.run(.fadeOut(withDuration: animationDuration))
    panel.run(slide(to: hiddenPanelPosition)) { [weak self] in
      self?.finishDismissal()
    }
  }

  // MARK: - Touches
  //
  // Reachable directly for the same reason `Button`'s press handling is:
  // `UITouch` locations cannot be set, so a test drives the location itself.

  func barrierTouchEnded(at location: CGPoint) {
    guard dismissesOnBackgroundTap, !isDismissing else { return }
    // The barrier receives the touch even when it lands on the panel, because
    // the panel's own children sit in front of it. Taps inside `panelRect` are
    // therefore not background taps.
    guard !panelRect.contains(location) else { return }

    dismiss()
  }

  // MARK: - Internal seams

  /// The cover. Internal so the spec can assert it takes touches and spans the
  /// area it was given; not part of the public API.
  let barrier: BarrierNode

  var isPresented: Bool { parent != nil }

  /// Whether a dismissal is under way. Internal because an animated dismissal
  /// is only observable from outside once it has finished, and a test asserting
  /// on removal alone would pass while the tap did nothing.
  private(set) var isDismissing = false

  /// Where the panel sits while off screen: below the cover's bottom edge by
  /// half the cover's height plus half the panel's, so a panel taller than the
  /// cover also starts clear of it.
  var hiddenPanelPosition: CGPoint {
    CGPoint(x: 0, y: -(coverSize.height / 2 + panelSize.height / 2))
  }

  // MARK: - Private

  private let panel: SKNode
  private let panelSize: CGSize
  private let dismissesOnBackgroundTap: Bool
  private let postAccessibilityNotification: AccessibilityPosting

  /// The panel's declared area in this node's coordinates, at rest.
  private var panelRect: CGRect {
    CGRect(
      x: -panelSize.width / 2, y: -panelSize.height / 2,
      width: panelSize.width, height: panelSize.height)
  }

  private func slide(to position: CGPoint) -> SKAction {
    let action = SKAction.move(to: position, duration: animationDuration)
    action.timingMode = .easeOut
    return action
  }

  private func finishDismissal() {
    removeFromParent()
    isDismissing = false
    postAccessibilityNotification(.layoutChanged)
    onDismissed?()
  }
}

/// The cover.
///
/// An `SKSpriteNode` subclass rather than a bare sprite because background-tap
/// dismissal needs the touch's location. Blocking happens as soon as the node
/// takes touches; reporting where the touch landed needs the override below.
final class BarrierNode: SKSpriteNode {
  var onTouchEnded: ((CGPoint) -> Void)?

  override func touchesEnded(_ touches: Set<UITouch>, with event: UIEvent?) {
    super.touchesEnded(touches, with: event)

    for touch in touches {
      onTouchEnded?(touch.location(in: self))
    }
  }
}
