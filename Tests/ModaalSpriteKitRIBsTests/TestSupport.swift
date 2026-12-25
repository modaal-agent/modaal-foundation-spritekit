// Copyright (c) 2026 Modaal.dev
// Licensed under the MIT License. See LICENSE file for details.

@testable import ModaalSpriteKitRIBs
import CombineRIBs
import SpriteKit
import UIKit

// MARK: - RIB doubles

final class TestInteractor: Interactor {
  private(set) var didBecomeActiveCount = 0
  private(set) var willResignActiveCount = 0

  override func didBecomeActive() {
    super.didBecomeActive()
    didBecomeActiveCount += 1
  }

  override func willResignActive() {
    super.willResignActive()
    willResignActiveCount += 1
  }
}

/// A node RIB that records the state of the world at the moment its interactor
/// is activated, so ordering guarantees can be asserted rather than assumed.
final class TestNodeRouter: Router<TestInteractor>, NodeRouting {
  let node: NodeControllable

  private(set) var hadParentWhenActivated: Bool?

  init(node: SKNode = SKNode()) {
    self.node = node
    let interactor = TestInteractor()
    super.init(interactor: interactor)
  }

  override func didLoad() {
    super.didLoad()
    hadParentWhenActivated = node.skNode.parent != nil
  }
}

/// A second node-RIB type, so `firstChild(ofType:)` has something to
/// discriminate against.
final class OtherTestNodeRouter: Router<TestInteractor>, NodeRouting {
  let node: NodeControllable

  init(node: SKNode = SKNode()) {
    self.node = node
    super.init(interactor: TestInteractor())
  }
}

final class TestParentRouter: Router<TestInteractor> {
  init() {
    super.init(interactor: TestInteractor())
  }
}

// MARK: - Scene doubles

/// A `BaseScene` subclass that counts every hook the base class promises to
/// call.
final class RecordingScene: BaseScene {
  private(set) var sceneDidMoveCount = 0
  private(set) var sceneWillMoveCount = 0
  private(set) var layoutCount = 0
  private(set) var safeAreaAtFirstLayout: UIEdgeInsets?
  private(set) var isPresentedDuringWillMove: Bool?

  override func sceneDidMove(to view: SKView) {
    super.sceneDidMove(to: view)
    sceneDidMoveCount += 1
  }

  override func sceneWillMove(from view: SKView) {
    super.sceneWillMove(from: view)
    sceneWillMoveCount += 1
    isPresentedDuringWillMove = isPresented
  }

  override func layoutScene() {
    super.layoutScene()
    layoutCount += 1
    if safeAreaAtFirstLayout == nil {
      safeAreaAtFirstLayout = safeAreaInsets
    }
  }
}

// MARK: - Helpers

/// Records the accessibility notifications a subject posts.
final class PostRecorder {
  private(set) var notifications = [UIAccessibility.Notification]()
  func record(_ notification: UIAccessibility.Notification) {
    notifications.append(notification)
  }
}

enum TestHost {
  /// A window-backed `SKView`, sized so presented scenes actually move to a
  /// view. A detached view never drives the scene lifecycle.
  static func makeWindowedView(size: CGSize = CGSize(width: 320, height: 480)) -> (SKView, UIWindow) {
    let view = SKView(frame: CGRect(origin: .zero, size: size))
    let window = UIWindow(frame: CGRect(origin: .zero, size: size))
    window.addSubview(view)
    window.isHidden = false
    return (view, window)
  }

  /// A window-hosted navigator, laid out so `view.safeAreaInsets` resolves.
  static func makeNavigator(
    size: CGSize = CGSize(width: 320, height: 480)) -> (SceneNavigator, UIWindow) {
      let navigator = SceneNavigator()
      let window = UIWindow(frame: CGRect(origin: .zero, size: size))
      window.rootViewController = navigator
      window.isHidden = false
      navigator.view.frame = CGRect(origin: .zero, size: size)
      navigator.view.layoutIfNeeded()
      return (navigator, window)
    }
}
