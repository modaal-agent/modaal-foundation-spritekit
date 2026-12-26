// Copyright (c) 2026 Modaal.dev
// Licensed under the MIT License. See LICENSE file for details.

@testable import ModaalSpriteKitRIBs
import ModaalSpriteKitUtils
import Nimble
import Quick
import SpriteKit
import UIKit

final class SceneNavigatorSpec: QuickSpec {
  static override func spec() {
    context("view") {
      it("is the SKView itself") {
        let (navigator, window) = TestHost.makeNavigator()

        expect(navigator.view) === navigator.skView
        _ = window
      }
      it("lists the scene's elements itself") {
        // A plain `SKView` hands iOS the scene, which iOS then keeps in memory
        // after the next one is presented.
        let (navigator, window) = TestHost.makeNavigator()

        expect(navigator.skView).to(beAKindOf(AccessibleSKView.self))
        _ = window
      }
    } // context("view")

    context("presentScene") {
      it("presents into the view") {
        let (navigator, window) = TestHost.makeNavigator()
        let scene = RecordingScene(size: navigator.view.bounds.size)

        navigator.presentScene(scene)

        expect(navigator.skView.scene) === scene
        expect(scene.sceneDidMoveCount) == 1
        _ = window
      }
      it("completes immediately when there was no scene on screen") {
        // Nothing to transition out of, so there is nothing to wait for.
        let (navigator, window) = TestHost.makeNavigator()
        var completed = false

        navigator.presentScene(
          RecordingScene(size: navigator.view.bounds.size),
          transition: nil,
          completion: { completed = true })

        expect(completed) == true
        _ = window
      }
      it("completes when the outgoing scene has left the view") {
        // This is the moment the parent router may detach the outgoing RIB.
        // Detaching any earlier tears the scene down mid-transition.
        let (navigator, window) = TestHost.makeNavigator()
        let outgoing = RecordingScene(size: navigator.view.bounds.size)
        navigator.presentScene(outgoing)

        var completed = false
        navigator.presentScene(
          RecordingScene(size: navigator.view.bounds.size),
          transition: nil,
          completion: { completed = true })

        expect(completed) == true
        expect(outgoing.sceneWillMoveCount) == 1
        _ = window
      }
      it("waits for the outgoing scene to depart before completing") {
        // With a transition, SpriteKit keeps the outgoing scene alive until
        // the animation finishes — the completion must wait with it.
        let (navigator, window) = TestHost.makeNavigator()
        let outgoing = RecordingScene(size: navigator.view.bounds.size)
        navigator.presentScene(outgoing)

        var completed = false
        navigator.presentScene(
          RecordingScene(size: navigator.view.bounds.size),
          transition: SKTransition.fade(withDuration: 60),
          completion: { completed = true })

        expect(completed) == false

        // SpriteKit sends this when the transition finishes and the outgoing
        // scene leaves the view. Driving it directly pins the wiring without
        // making the test wait on a render loop.
        outgoing.willMove(from: navigator.skView)

        expect(completed) == true
        _ = window
      }
      it("completes immediately when the outgoing scene is not a BaseScene") {
        // Degraded but safe: a plain SKScene publishes no lifecycle, so the
        // parent detaches early rather than never. This is why every scene in
        // the app should subclass BaseScene.
        let (navigator, window) = TestHost.makeNavigator()
        navigator.presentScene(SKScene(size: navigator.view.bounds.size))

        var completed = false
        navigator.presentScene(
          RecordingScene(size: navigator.view.bounds.size),
          transition: SKTransition.fade(withDuration: 5),
          completion: { completed = true })

        expect(completed) == true
        _ = window
      }
      it("completes each presentation independently") {
        let (navigator, window) = TestHost.makeNavigator()
        navigator.presentScene(RecordingScene(size: navigator.view.bounds.size))

        var completions = 0
        navigator.presentScene(
          RecordingScene(size: navigator.view.bounds.size),
          transition: nil,
          completion: { completions += 1 })
        navigator.presentScene(
          RecordingScene(size: navigator.view.bounds.size),
          transition: nil,
          completion: { completions += 1 })

        expect(completions) == 2
        _ = window
      }
    } // context("presentScene")

    context("VoiceOver") {
      /// A navigator that has presented one scene, and what it posts from then
      /// on.
      @MainActor
      func makePresented(_ scene: SKScene) -> (SceneNavigator, UIWindow, PostRecorder) {
        let (navigator, window) = TestHost.makeNavigator()
        let recorder = PostRecorder()
        navigator.postAccessibilityNotification = { recorder.record($0) }
        if let scene = scene as? RecordingScene {
          navigator.presentScene(scene)
        } else {
          navigator.skView.presentScene(scene)
        }
        return (navigator, window, recorder)
      }

      it("is told that the screen changed, once the outgoing scene has left") {
        // Before the completion: a notification the caller posts there, with the
        // control VoiceOver is to go to, has to be the later one.
        let outgoing = RecordingScene(size: CGSize(width: 320, height: 480))
        let (navigator, window, recorder) = makePresented(outgoing)
        var postsAtCompletion: Int?

        navigator.presentScene(
          RecordingScene(size: navigator.view.bounds.size),
          transition: SKTransition.fade(withDuration: 60),
          completion: { postsAtCompletion = recorder.notifications.count })
        expect(recorder.notifications).to(beEmpty())

        outgoing.willMove(from: navigator.skView)

        expect(postsAtCompletion) == 1
        expect(recorder.notifications) == [.screenChanged]
        _ = window
      }
      it("is told without a completion, too") {
        let (navigator, window, recorder) = makePresented(
          RecordingScene(size: CGSize(width: 320, height: 480)))

        navigator.presentScene(RecordingScene(size: navigator.view.bounds.size))

        expect(recorder.notifications) == [.screenChanged]
        _ = window
      }
      it("is told when a plain SKScene is replaced") {
        let (navigator, window, recorder) = makePresented(
          SKScene(size: CGSize(width: 320, height: 480)))

        navigator.presentScene(RecordingScene(size: navigator.view.bounds.size))

        expect(recorder.notifications) == [.screenChanged]
        _ = window
      }
      it("is told at the start of the transition that replaces a plain SKScene") {
        // Nothing says when such a scene has left, so the completion does not
        // wait for that either.
        let (navigator, window, recorder) = makePresented(
          SKScene(size: CGSize(width: 320, height: 480)))
        var postsAtCompletion: Int?

        navigator.presentScene(
          RecordingScene(size: navigator.view.bounds.size),
          transition: SKTransition.fade(withDuration: 60),
          completion: { postsAtCompletion = recorder.notifications.count })

        expect(postsAtCompletion) == 1
        expect(recorder.notifications) == [.screenChanged]
        _ = window
      }
      it("is not told about the first scene, which replaces nothing") {
        let (_, window, recorder) = makePresented(
          RecordingScene(size: CGSize(width: 320, height: 480)))

        expect(recorder.notifications).to(beEmpty())
        _ = window
      }
    } // context("VoiceOver")

    context("safe area") {
      it("hands the incoming scene the insets before its first layout") {
        // A scene that lays out at zero and then immediately re-lays out is a
        // visible jump on the first frame.
        let (navigator, window) = TestHost.makeNavigator()
        navigator.additionalSafeAreaInsets = UIEdgeInsets(top: 47, left: 0, bottom: 34, right: 0)
        navigator.view.layoutIfNeeded()

        let scene = RecordingScene(size: navigator.view.bounds.size)
        navigator.presentScene(scene)

        // `additionalSafeAreaInsets` stacks on top of the device's own, so the
        // expectation is the host view's resolved insets, not the added ones.
        expect(scene.safeAreaAtFirstLayout) == navigator.view.safeAreaInsets
        expect(scene.safeAreaAtFirstLayout?.top).to(beGreaterThanOrEqualTo(47))
        expect(scene.safeAreaAtFirstLayout?.bottom).to(beGreaterThanOrEqualTo(34))
        _ = window
      }
      it("forwards later inset changes to the presented scene") {
        let (navigator, window) = TestHost.makeNavigator()
        let scene = RecordingScene(size: navigator.view.bounds.size)
        navigator.presentScene(scene)

        expect(scene.safeAreaInsets) == navigator.view.safeAreaInsets

        navigator.additionalSafeAreaInsets = UIEdgeInsets(top: 47, left: 0, bottom: 34, right: 0)
        navigator.view.layoutIfNeeded()

        expect(scene.safeAreaInsets) == navigator.view.safeAreaInsets
        expect(scene.safeAreaInsets.top).to(beGreaterThanOrEqualTo(47))
        _ = window
      }
    } // context("safe area")

    context("presentNode / dismissNode") {
      it("parents the node at the requested position") {
        let (navigator, window) = TestHost.makeNavigator()
        let parent = SKNode()
        let node = SKNode()
        var completed = false

        navigator.presentNode(
          node,
          in: parent,
          position: CGPoint(x: 10, y: 20),
          completion: { completed = true })

        expect(node.parent) === parent
        expect(node.position) == CGPoint(x: 10, y: 20)
        expect(completed) == true
        _ = window
      }
      it("removes the node from its parent") {
        let (navigator, window) = TestHost.makeNavigator()
        let parent = SKNode()
        let node = SKNode()
        navigator.presentNode(node, in: parent, position: .zero)
        var completed = false

        navigator.dismissNode(node, completion: { completed = true })

        expect(node.parent).to(beNil())
        expect(completed) == true
        _ = window
      }
    } // context("presentNode / dismissNode")

    context("setShowsDebugStats") {
      it("toggles all three overlays together") {
        let (navigator, window) = TestHost.makeNavigator()

        navigator.setShowsDebugStats(true)
        expect(navigator.skView.showsFPS) == true
        expect(navigator.skView.showsNodeCount) == true
        expect(navigator.skView.showsDrawCount) == true

        navigator.setShowsDebugStats(false)
        expect(navigator.skView.showsFPS) == false
        expect(navigator.skView.showsNodeCount) == false
        expect(navigator.skView.showsDrawCount) == false
        _ = window
      }
    } // context("setShowsDebugStats")
  }
}
