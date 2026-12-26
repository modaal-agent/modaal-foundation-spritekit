// Copyright (c) 2026 Modaal.dev
// Licensed under the MIT License. See LICENSE file for details.

import Combine
import Foundation
import ModaalSpriteKitUtils
import SpriteKit
import UIKit

/// The UIKit host for the app's SpriteKit surface.
///
/// Its view *is* the `SKView`, so a full-surface SpriteKit app has exactly one
/// view controller and SpriteKit draws the whole screen. This controller is
/// also the one to present UIKit from: modal presentation, photo pickers,
/// share sheets and alerts each need a presenting view controller.
///
/// Routers depend on `SceneNavigable`, not on this class.
open class SceneNavigator: UIViewController, SceneNavigable {

  /// The view scenes are presented in — this controller's own view.
  ///
  /// An `AccessibleSKView`, so VoiceOver and UI tests find the presented
  /// scene's controls, and a scene they have read is freed once it has left.
  public lazy var skView: SKView = AccessibleSKView()

  public init() {
    super.init(nibName: nil, bundle: nil)
  }

  @available(*, unavailable)
  public required init?(coder: NSCoder) {
    fatalError("init(coder:) has not been implemented")
  }

  // MARK: - UIViewController

  open override func loadView() {
    view = skView
  }

  open override func viewSafeAreaInsetsDidChange() {
    super.viewSafeAreaInsetsDidChange()

    // `SKScene` has no safe-area property of its own, so the view's insets are
    // pushed into it here. Without this forwarding, chrome laid out against
    // the scene's edges sits under the notch and the home indicator.
    forwardSafeAreaInsets(to: skView.scene)
  }

  // MARK: - SceneNavigable

  /// Present a scene, replacing whatever is on screen.
  ///
  /// `completion` runs when the *outgoing* scene has left the view, which is
  /// the end of the transition — this is the only correct moment to detach the
  /// outgoing RIB. The signal comes from the outgoing scene's `BaseScene`
  /// lifecycle publisher.
  ///
  /// Two cases complete immediately instead: there was no scene on screen, so
  /// there is no transition; and the outgoing scene is not a `BaseScene`, so
  /// nothing publishes its lifecycle. In the second case the parent detaches
  /// at the start of the transition rather than at its end, which tears the
  /// outgoing RIB down while the transition is still rendering it. Subclass
  /// `BaseScene` for every scene to stay on the first path.
  ///
  /// `.screenChanged` is posted whenever a scene was replaced, right before
  /// `completion`, so that a notification posted in `completion`, such as one
  /// that moves VoiceOver to a certain control, comes after it. UIKit does this
  /// for a view controller; for a scene nothing else does, and VoiceOver would
  /// stay on an element of the scene that left.
  public func presentScene(
    _ scene: SceneControllable,
    transition: SKTransition?,
    completion: (() -> Void)?) {
      let incoming = scene.skScene

      guard let outgoing = skView.scene as? BaseScene else {
        let replacesScene = skView.scene != nil
        present(incoming, transition: replacesScene ? transition : nil)
        if replacesScene { postAccessibilityNotification(.screenChanged) }
        completion?()
        return
      }

      awaitDeparture(of: outgoing) { [weak self] in
        self?.postAccessibilityNotification(.screenChanged)
        completion?()
      }

      present(incoming, transition: transition)
    }

  public func presentNode(
    _ node: NodeControllable,
    in parent: SKNode,
    position: CGPoint,
    completion: (() -> Void)?) {
      let skNode = node.skNode
      skNode.position = position
      parent.addChild(skNode)
      completion?()
    }

  public func dismissNode(_ node: NodeControllable, completion: (() -> Void)?) {
    node.skNode.removeFromParent()
    completion?()
  }

  public func setShowsDebugStats(_ show: Bool) {
    skView.showsFPS = show
    skView.showsNodeCount = show
    skView.showsDrawCount = show
  }

  // MARK: - Internal seams

  /// Where the `.screenChanged` posts go. Internal so the spec can pin when
  /// they are made; not part of the public API.
  var postAccessibilityNotification: (UIAccessibility.Notification) -> Void = {
    UIAccessibility.post(notification: $0, argument: nil)
  }

  // MARK: - Private

  private var departureCancellables = [UUID: AnyCancellable]()

  private func present(_ scene: SKScene, transition: SKTransition?) {
    // Insets first: the scene's first `layoutScene()` runs inside
    // `presentScene`, and it should see the real safe area rather than laying
    // out at zero and immediately re-laying out.
    forwardSafeAreaInsets(to: scene)

    if let transition {
      skView.presentScene(scene, transition: transition)
    } else {
      skView.presentScene(scene)
    }
  }

  private func forwardSafeAreaInsets(to scene: SKScene?) {
    guard let scene = scene as? BaseScene else { return }
    guard isViewLoaded else { return }

    scene.updateSafeAreaInsets(view.safeAreaInsets)
  }

  private func awaitDeparture(of scene: BaseScene, then completion: @escaping () -> Void) {
    let token = UUID()
    var hasFired = false

    let fire: () -> Void = { [weak self] in
      guard !hasFired else { return }
      hasFired = true
      self?.departureCancellables[token] = nil
      completion()
    }

    departureCancellables[token] = scene.lifecycle
      .filter { $0 == .willMoveFromView }
      .first()
      // `receiveCompletion` covers the case where the outgoing scene is
      // released without ever leaving a view: the publisher finishes without
      // sending `.willMoveFromView`, and the caller's completion still runs.
      .sink(receiveCompletion: { _ in fire() }, receiveValue: { _ in fire() })
  }
}
