// Copyright (c) 2026 Modaal.dev
// Licensed under the MIT License. See LICENSE file for details.

import Combine
import Foundation
import SpriteKit
import UIKit

/// The UIKit host for the app's SpriteKit surface.
///
/// Its view *is* the `SKView`, so there is exactly one view controller in a
/// full-surface SpriteKit app and the whole screen is drawn by SpriteKit. It is
/// also the app's escape hatch back into UIKit: modal presentation, photo
/// pickers, share sheets and alerts all need a presenting view controller, and
/// this is it.
///
/// Routers depend on `SceneNavigable`, not on this class.
open class SceneNavigator: UIViewController, SceneNavigable {

  /// The view scenes are presented in — this controller's own view.
  public lazy var skView: SKView = SKView()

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

    // SpriteKit has no notion of the notch or the home indicator, so the
    // insets have to be pushed into the scene by hand. Without this, chrome
    // laid out against the scene edges sits under system furniture.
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
  /// Two cases complete immediately instead: there was no scene on screen
  /// (nothing to transition out of), and the outgoing scene is not a
  /// `BaseScene` (nothing publishes its lifecycle). The second is degraded but
  /// safe — the parent detaches early rather than never — and is the reason
  /// every scene in the app should subclass `BaseScene`.
  public func presentScene(
    _ scene: SceneControllable,
    transition: SKTransition?,
    completion: (() -> Void)?) {
      let incoming = scene.skScene

      guard let outgoing = skView.scene as? BaseScene else {
        present(incoming, transition: skView.scene == nil ? nil : transition)
        completion?()
        return
      }

      if let completion {
        awaitDeparture(of: outgoing, then: completion)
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
      // The completion also fires if the outgoing scene is released without
      // ever leaving a view. Detaching early beats never detaching at all.
      .sink(receiveCompletion: { _ in fire() }, receiveValue: { _ in fire() })
  }
}
