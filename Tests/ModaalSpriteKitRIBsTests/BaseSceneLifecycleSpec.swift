// Copyright (c) 2026 Modaal.dev
// Licensed under the MIT License. See LICENSE file for details.

@testable import ModaalSpriteKitRIBs
import Combine
import Nimble
import Quick
import SpriteKit
import UIKit

final class BaseSceneLifecycleSpec: QuickSpec {
  static override func spec() {
    context("presentation") {
      it("calls the subclass hook and lays out once") {
        let (view, window) = TestHost.makeWindowedView()
        let scene = RecordingScene(size: view.bounds.size)

        view.presentScene(scene)

        expect(scene.sceneDidMoveCount) == 1
        expect(scene.layoutCount) == 1
        expect(scene.isPresented) == true
        _ = window
      }
      it("publishes didMoveToView") {
        let (view, window) = TestHost.makeWindowedView()
        let scene = RecordingScene(size: view.bounds.size)
        var events = [SceneLifecycleEvent]()
        let cancellable = scene.lifecycle.sink { events.append($0) }

        view.presentScene(scene)

        expect(events) == [.didMoveToView]
        cancellable.cancel()
        _ = window
      }
      it("lays out after the node tree is built, not before") {
        // `layoutScene()` positions what `sceneDidMove(to:)` created; running
        // it first would position nothing.
        final class OrderingScene: BaseScene {
          private(set) var order = [String]()
          override func sceneDidMove(to view: SKView) { order.append("build") }
          override func layoutScene() { order.append("layout") }
        }

        let (view, window) = TestHost.makeWindowedView()
        let scene = OrderingScene(size: view.bounds.size)

        view.presentScene(scene)

        expect(scene.order) == ["build", "layout"]
        _ = window
      }
    } // context("presentation")

    context("departure") {
      it("publishes willMoveFromView when another scene replaces it") {
        let (view, window) = TestHost.makeWindowedView()
        let outgoing = RecordingScene(size: view.bounds.size)
        view.presentScene(outgoing)

        var events = [SceneLifecycleEvent]()
        let cancellable = outgoing.lifecycle.sink { events.append($0) }

        view.presentScene(RecordingScene(size: view.bounds.size))

        expect(events) == [.willMoveFromView]
        expect(outgoing.sceneWillMoveCount) == 1
        expect(outgoing.isPresented) == false
        cancellable.cancel()
        _ = window
      }
      it("runs the subclass teardown hook while the scene is still presented") {
        // Teardown code frequently touches `view` or running actions; flipping
        // `isPresented` before the hook would make that state inconsistent.
        let (view, window) = TestHost.makeWindowedView()
        let outgoing = RecordingScene(size: view.bounds.size)
        view.presentScene(outgoing)

        view.presentScene(RecordingScene(size: view.bounds.size))

        expect(outgoing.isPresentedDuringWillMove) == true
        _ = window
      }
      it("publishes departure after the subclass hook has run") {
        // Subscribers detach the RIB that owns this scene, which can release
        // the scene itself — so the hook must have finished by then.
        final class OrderingScene: BaseScene {
          var order = [String]()
          override func sceneWillMove(from view: SKView) { order.append("teardown") }
        }

        let (view, window) = TestHost.makeWindowedView()
        let outgoing = OrderingScene(size: view.bounds.size)
        view.presentScene(outgoing)

        let cancellable = outgoing.lifecycle
          .filter { $0 == .willMoveFromView }
          .sink { [weak outgoing] _ in outgoing?.order.append("published") }

        view.presentScene(RecordingScene(size: view.bounds.size))

        expect(outgoing.order) == ["teardown", "published"]
        cancellable.cancel()
        _ = window
      }
    } // context("departure")

    context("layout") {
      it("re-lays out on a size change") {
        let (view, window) = TestHost.makeWindowedView()
        let scene = RecordingScene(size: view.bounds.size)
        view.presentScene(scene)
        let baseline = scene.layoutCount

        scene.size = CGSize(width: 500, height: 500)

        expect(scene.layoutCount) == baseline + 1
        _ = window
      }
      it("does not re-lay out when the size is set to the same value") {
        let (view, window) = TestHost.makeWindowedView()
        let scene = RecordingScene(size: view.bounds.size)
        view.presentScene(scene)
        let baseline = scene.layoutCount

        scene.size = scene.size

        expect(scene.layoutCount) == baseline
        _ = window
      }
      it("does not lay out before the scene is presented") {
        // SpriteKit fires `didChangeSize` while the scene is being configured;
        // laying out then would run against a node tree that does not exist.
        let scene = RecordingScene(size: CGSize(width: 100, height: 100))

        scene.size = CGSize(width: 200, height: 200)

        expect(scene.layoutCount) == 0
        expect(scene.sceneDidMoveCount) == 0
      }
      it("builds once and lays out many times") {
        // The contract that keeps a rotation from accumulating a second copy
        // of the whole node tree.
        let (view, window) = TestHost.makeWindowedView()
        let scene = RecordingScene(size: view.bounds.size)
        view.presentScene(scene)

        scene.size = CGSize(width: 400, height: 400)
        scene.size = CGSize(width: 500, height: 500)
        scene.updateSafeAreaInsets(UIEdgeInsets(top: 47, left: 0, bottom: 34, right: 0))

        expect(scene.sceneDidMoveCount) == 1
        expect(scene.layoutCount) == 4
        _ = window
      }
    } // context("layout")

    context("safe area") {
      it("starts at zero") {
        expect(RecordingScene(size: CGSize(width: 100, height: 100)).safeAreaInsets) == .zero
      }
      it("re-lays out when the insets change") {
        let (view, window) = TestHost.makeWindowedView()
        let scene = RecordingScene(size: view.bounds.size)
        view.presentScene(scene)
        let baseline = scene.layoutCount

        scene.updateSafeAreaInsets(UIEdgeInsets(top: 47, left: 0, bottom: 34, right: 0))

        expect(scene.safeAreaInsets.top) == 47
        expect(scene.layoutCount) == baseline + 1
        _ = window
      }
      it("ignores a repeated inset update") {
        let (view, window) = TestHost.makeWindowedView()
        let scene = RecordingScene(size: view.bounds.size)
        view.presentScene(scene)
        let insets = UIEdgeInsets(top: 47, left: 0, bottom: 34, right: 0)
        scene.updateSafeAreaInsets(insets)
        let baseline = scene.layoutCount

        scene.updateSafeAreaInsets(insets)

        expect(scene.layoutCount) == baseline
        _ = window
      }
      it("publishes inset changes") {
        let scene = RecordingScene(size: CGSize(width: 100, height: 100))
        var received = [UIEdgeInsets]()
        let cancellable = scene.safeAreaInsetsPublisher.sink { received.append($0) }

        scene.updateSafeAreaInsets(UIEdgeInsets(top: 47, left: 0, bottom: 34, right: 0))

        expect(received).to(haveCount(1))
        expect(received.first?.bottom) == 34
        cancellable.cancel()
      }
      it("insets the safe-area frame inside the scene frame") {
        let (view, window) = TestHost.makeWindowedView(size: CGSize(width: 320, height: 480))
        let scene = RecordingScene(size: CGSize(width: 320, height: 480))
        scene.scaleMode = .resizeFill
        view.presentScene(scene)

        scene.updateSafeAreaInsets(UIEdgeInsets(top: 47, left: 0, bottom: 34, right: 0))

        // Converting through the view means the result carries the view's
        // float precision, so compare within a sub-pixel tolerance.
        expect(scene.safeAreaFrame.height).to(beCloseTo(scene.frame.height - 47 - 34, within: 0.01))
        expect(scene.safeAreaFrame.width).to(beCloseTo(scene.frame.width, within: 0.01))
        // Scene coordinates grow upwards, so the top inset comes off the top.
        expect(scene.safeAreaFrame.minY).to(beCloseTo(34, within: 0.01))
        _ = window
      }
      it("falls back to the scene frame with no insets") {
        let (view, window) = TestHost.makeWindowedView()
        let scene = RecordingScene(size: view.bounds.size)
        view.presentScene(scene)

        expect(scene.safeAreaFrame) == scene.frame
        _ = window
      }
      it("falls back to the scene frame when not in a view") {
        let scene = RecordingScene(size: CGSize(width: 320, height: 480))
        scene.updateSafeAreaInsets(UIEdgeInsets(top: 47, left: 0, bottom: 34, right: 0))

        expect(scene.safeAreaFrame) == scene.frame
      }
    } // context("safe area")
  }
}
