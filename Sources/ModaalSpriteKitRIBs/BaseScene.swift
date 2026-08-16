// Copyright (c) 2026 Modaal.dev
// Licensed under the MIT License. See LICENSE file for details.

import Combine
import SpriteKit
import UIKit

/// The points in a scene's life that a presenting router needs to observe.
public enum SceneLifecycleEvent: Equatable {
  /// The scene has been presented in a view.
  case didMoveToView
  /// The scene is leaving its view — the transition into the next scene has
  /// finished, and this scene is about to be released by the view.
  case willMoveFromView
}

/// The base class for every scene in the app.
///
/// Subclass this rather than `SKScene`. It adds three things `SKScene` does
/// not provide:
///
/// 1. **Lifecycle that presenters can observe.** `didMove(to:)` and
///    `willMove(from:)` are `final` here and republished as `lifecycle`. A
///    subclass that overrode them and omitted the `super` call would break the
///    presenting router's transition completion, and leak the outgoing RIB
///    with it, since the parent detaches in that completion. Override
///    `sceneDidMove(to:)` / `sceneWillMove(from:)` instead; this class calls
///    them from the `final` overrides, so there is no `super` call for a
///    subclass to omit.
/// 2. **Layout that is safe to re-run.** `didChangeSize(_:)` is `final` and
///    routed to `layoutScene()`, which is called on every size change, on
///    every safe-area change, and once after presentation. It must be
///    idempotent: *position* nodes there, do not *build* them there. Building
///    in a size-change hook accumulates a fresh copy of the whole node tree on
///    every rotation. Build in `sceneDidMove(to:)` or lazily.
/// 3. **Safe areas.** SpriteKit knows nothing about the notch or the home
///    indicator. `SceneNavigator` forwards the hosting view's insets here;
///    lay chrome out against `safeAreaFrame` rather than against `frame`.
///
/// All members are main-thread only, like the rest of SpriteKit.
open class BaseScene: SKScene {

  // MARK: - Lifecycle observation

  /// Scene lifecycle events, for whoever presented this scene.
  ///
  /// Completes when the scene is deallocated.
  public var lifecycle: AnyPublisher<SceneLifecycleEvent, Never> {
    lifecycleSubject.eraseToAnyPublisher()
  }

  /// Whether the scene is currently presented in a view.
  public private(set) var isPresented: Bool = false

  // MARK: - Safe area

  /// Insets of the hosting view's safe area, forwarded by the navigator.
  ///
  /// `.zero` until the scene is presented in a `SceneNavigator`, and `.zero`
  /// for scenes presented in a plain `SKView` that does not forward them.
  public private(set) var safeAreaInsets: UIEdgeInsets = .zero

  /// Safe-area changes, for callers that subscribe instead of overriding
  /// `layoutScene()`.
  public var safeAreaInsetsPublisher: AnyPublisher<UIEdgeInsets, Never> {
    safeAreaInsetsSubject.eraseToAnyPublisher()
  }

  /// The part of the scene that is not covered by system chrome, in scene
  /// coordinates.
  ///
  /// Equal to `frame` when the scene is not in a view or the insets are zero.
  /// Honours `scaleMode` and `anchorPoint`, because the conversion goes
  /// through the view rather than assuming a 1:1 point mapping.
  public var safeAreaFrame: CGRect {
    guard let view, safeAreaInsets != .zero else { return frame }

    let insetViewRect = view.bounds.inset(by: safeAreaInsets)
    guard !insetViewRect.isEmpty else { return frame }

    // The view's y axis points down and the scene's points up, so the view
    // rect's bottom-left corner is (minX, maxY) in view space.
    let bottomLeft = convertPoint(fromView: CGPoint(x: insetViewRect.minX, y: insetViewRect.maxY))
    let topRight = convertPoint(fromView: CGPoint(x: insetViewRect.maxX, y: insetViewRect.minY))

    return CGRect(
      x: min(bottomLeft.x, topRight.x),
      y: min(bottomLeft.y, topRight.y),
      width: abs(topRight.x - bottomLeft.x),
      height: abs(topRight.y - bottomLeft.y))
  }

  // MARK: - Subclass hooks

  /// The scene has been presented. Build the node tree here.
  ///
  /// Called once per presentation, before the first `layoutScene()`.
  open func sceneDidMove(to view: SKView) {
    // No-op
  }

  /// The scene is leaving its view. Release caches and stop timers here.
  ///
  /// Called before the presenting router is told the transition has finished.
  open func sceneWillMove(from view: SKView) {
    // No-op
  }

  /// Position the node tree for the current `size` and `safeAreaFrame`.
  ///
  /// Called after presentation, on every size change, and on every safe-area
  /// change — so it must be idempotent. Move and resize nodes here; create
  /// them in `sceneDidMove(to:)`.
  open func layoutScene() {
    // No-op
  }

  // MARK: - SKScene

  public final override func didMove(to view: SKView) {
    super.didMove(to: view)

    isPresented = true
    sceneDidMove(to: view)
    layoutScene()
    lifecycleSubject.send(.didMoveToView)
  }

  public final override func willMove(from view: SKView) {
    sceneWillMove(from: view)
    isPresented = false

    super.willMove(from: view)

    // Sent last: subscribers use this to detach the RIB that owns this scene,
    // which may release the scene itself.
    lifecycleSubject.send(.willMoveFromView)
  }

  public final override func didChangeSize(_ oldSize: CGSize) {
    super.didChangeSize(oldSize)

    // SpriteKit calls this while the scene is being configured, before the
    // subclass has anything to lay out.
    guard isPresented, oldSize != size else { return }

    layoutScene()
  }

  // MARK: - Navigator plumbing

  /// Adopt the hosting view's safe-area insets.
  ///
  /// Called by `SceneNavigator`; there is no reason for scene or RIB code to
  /// call it. Re-lays out only when the insets actually change.
  public func updateSafeAreaInsets(_ insets: UIEdgeInsets) {
    guard insets != safeAreaInsets else { return }

    safeAreaInsets = insets
    safeAreaInsetsSubject.send(insets)

    guard isPresented else { return }
    layoutScene()
  }

  // MARK: - Private

  private let lifecycleSubject = PassthroughSubject<SceneLifecycleEvent, Never>()
  private let safeAreaInsetsSubject = PassthroughSubject<UIEdgeInsets, Never>()

  deinit {
    lifecycleSubject.send(completion: .finished)
    safeAreaInsetsSubject.send(completion: .finished)
  }
}
