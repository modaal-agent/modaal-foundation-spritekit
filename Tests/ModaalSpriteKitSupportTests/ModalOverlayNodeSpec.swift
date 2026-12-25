// Copyright (c) 2026 Modaal.dev
// Licensed under the MIT License. See LICENSE file for details.

@testable import ModaalSpriteKitSupport
import ModaalSpriteKitUtils
import Nimble
import Quick
import SpriteKit
import UIKit

final class ModalOverlayNodeSpec: QuickSpec {
  static override func spec() {
    let coverSize = CGSize(width: 400, height: 600)
    let panelSize = CGSize(width: 240, height: 160)

    final class PostRecorder {
      private(set) var notifications = [UIAccessibility.Notification]()
      func record(_ notification: UIAccessibility.Notification) {
        notifications.append(notification)
      }
    }

    func makeSUT(
      panelSize: CGSize = panelSize,
      dismissesOnBackgroundTap: Bool = false,
      recorder: PostRecorder? = nil,
      panel: SKNode = SKNode()) -> ModalOverlayNode {
        ModalOverlayNode(
          coverSize: coverSize,
          panel: panel,
          panelSize: panelSize,
          dismissesOnBackgroundTap: dismissesOnBackgroundTap,
          postAccessibilityNotification: { recorder?.record($0) })
      }

    context("construction") {
      it("covers the area it was given, and takes touches") {
        // SpriteKit delivers a touch to the frontmost interactive node
        // containing the point, so a cover that takes touches receives every
        // touch inside it and the nodes behind it receive none.
        let sut = makeSUT()

        expect(sut.barrier.size) == coverSize
        expect(sut.barrier.isUserInteractionEnabled) == true
      }
      it("puts the panel in front of the barrier") {
        let panel = SKNode()
        let sut = makeSUT(panel: panel)

        expect(panel.parent) === sut
        expect(panel.zPosition) > sut.barrier.zPosition
      }
      it("re-covers when the scene resizes") {
        // A cover sized once at init no longer matches the scene after a
        // rotation, and the uncovered strip passes touches through.
        let sut = makeSUT()

        sut.coverSize = CGSize(width: 600, height: 400)

        expect(sut.barrier.size) == CGSize(width: 600, height: 400)
      }
      it("re-parks a panel that is waiting off screen") {
        let panel = SKNode()
        let sut = makeSUT(panel: panel)
        panel.position = sut.hiddenPanelPosition

        sut.coverSize = CGSize(width: 600, height: 1000)

        expect(panel.position) == sut.hiddenPanelPosition
        expect(panel.position.y) == -(1000 / 2 + panelSize.height / 2)
      }
      it("starts the panel clear of the cover, even when it is taller") {
        // A panel taller than the screen still has to begin off it, or the
        // slide starts with the panel already half visible.
        let tall = makeSUT(panelSize: CGSize(width: 240, height: 900))
        let top = tall.hiddenPanelPosition.y + 900 / 2

        expect(top) <= -coverSize.height / 2
      }
    } // context("construction")

    context("present") {
      it("adds the overlay to the parent") {
        let parent = SKNode()
        let sut = makeSUT()

        sut.present(in: parent, animated: false)

        expect(sut.parent) === parent
        expect(sut.isPresented) == true
      }
      it("puts the panel at rest immediately when not animated") {
        let panel = SKNode()
        let sut = makeSUT(panel: panel)

        let parent = SKNode()
        sut.present(in: parent, animated: false)

        expect(panel.position) == CGPoint.zero
        expect(sut.barrier.alpha) == 1
      }
      it("starts the panel off screen and moves it in when animated") {
        let panel = SKNode()
        let sut = makeSUT(panel: panel)

        let parent = SKNode()
        sut.present(in: parent, animated: true)

        expect(panel.position) == sut.hiddenPanelPosition
        expect(panel.hasActions()) == true
        expect(sut.barrier.alpha) == 0
      }
      it("ignores a second present, so a double tap cannot stack two") {
        let parent = SKNode()
        let sut = makeSUT()

        sut.present(in: parent, animated: false)
        sut.present(in: parent, animated: false)

        expect(parent.children.count) == 1
      }
      it("tells VoiceOver to re-collect its elements") {
        // Without the post, iOS keeps offering the elements it collected last
        // time and focus lands on a button behind the panel.
        let recorder = PostRecorder()
        let sut = makeSUT(recorder: recorder)

        let parent = SKNode()
        sut.present(in: parent, animated: false)

        expect(recorder.notifications) == [.layoutChanged]
      }
      it("leaves only the panel's elements in an AccessibleSKView") {
        let view = AccessibleSKView(frame: CGRect(origin: .zero, size: coverSize))
        let window = UIWindow(frame: CGRect(origin: .zero, size: coverSize))
        window.addSubview(view)
        window.isHidden = false
        let scene = SKScene(size: coverSize)
        scene.scaleMode = .resizeFill
        view.presentScene(scene)
        @MainActor
        func labels() -> [String?] {
          (view.accessibilityElements ?? []).map { ($0 as? NSObject)?.accessibilityLabel }
        }

        let play = Button(texture: nil, size: CGSize(width: 100, height: 50))
        play.accessibilityLabel = "Play"
        scene.addChild(play)
        let close = Button(texture: nil, size: CGSize(width: 100, height: 50))
        close.accessibilityLabel = "Close"
        let panel = SKNode()
        panel.addChild(close)
        let sut = makeSUT(panel: panel)
        expect(labels()) == ["Play"]

        sut.present(in: scene, animated: false)
        expect(labels()) == ["Close"]

        sut.dismiss(animated: false)
        expect(labels()) == ["Play"]
        _ = window
      }
    } // context("present")

    context("dismiss") {
      it("removes the overlay") {
        let parent = SKNode()
        let sut = makeSUT()
        sut.present(in: parent, animated: false)

        sut.dismiss(animated: false)

        expect(sut.parent).to(beNil())
        expect(parent.children).to(beEmpty())
      }
      it("calls back after the overlay has left the tree") {
        // A caller that rebuilds its scene from this callback must not be doing
        // it while the overlay is still a child.
        let sut = makeSUT()
        let parent = SKNode()
        sut.present(in: parent, animated: false)
        var parentAtCallback: SKNode?
        var called = false
        sut.onDismissed = { [weak sut] in
          called = true
          parentAtCallback = sut?.parent
        }

        sut.dismiss(animated: false)

        expect(called) == true
        expect(parentAtCallback).to(beNil())
      }
      it("posts on the way out as well as the way in, and only there") {
        let recorder = PostRecorder()
        let sut = makeSUT(recorder: recorder)

        let parent = SKNode()
        sut.present(in: parent, animated: false)
        sut.dismiss(animated: false)

        expect(recorder.notifications) == [.layoutChanged, .layoutChanged]
      }
      it("does nothing when it was never presented") {
        let recorder = PostRecorder()
        let sut = makeSUT(recorder: recorder)

        sut.dismiss(animated: false)

        expect(recorder.notifications).to(beEmpty())
      }
      it("runs the slide out before removing, when animated") {
        let panel = SKNode()
        let sut = makeSUT(panel: panel)
        let parent = SKNode()
        sut.present(in: parent, animated: false)

        sut.dismiss(animated: true)

        expect(sut.parent).toNot(beNil())
        expect(panel.hasActions()) == true
      }
    } // context("dismiss")

    context("background tap") {
      // A background tap dismisses the way a button would — animated — so what
      // these assert is that the dismissal *began*. Asserting on removal alone
      // would pass for a tap that did nothing at all, since the node only
      // leaves the tree when the slide finishes.
      it("swallows the tap by default rather than dismissing") {
        // Off by default, so a confirmation the player has to answer is not
        // dismissed by a stray tap.
        let sut = makeSUT(dismissesOnBackgroundTap: false)
        let parent = SKNode()
        sut.present(in: parent, animated: false)

        sut.barrierTouchEnded(at: CGPoint(x: 0, y: 280))

        expect(sut.isDismissing) == false
        expect(sut.parent) === parent
      }
      it("dismisses on a tap outside the panel when asked") {
        let sut = makeSUT(dismissesOnBackgroundTap: true)
        let parent = SKNode()
        sut.present(in: parent, animated: false)

        sut.barrierTouchEnded(at: CGPoint(x: 0, y: 280))

        expect(sut.isDismissing) == true
      }
      it("treats the panel's own area as not background") {
        // The barrier receives the touch even when it lands on the panel,
        // because the panel's own children sit in front of it.
        let sut = makeSUT(dismissesOnBackgroundTap: true)
        let parent = SKNode()
        sut.present(in: parent, animated: false)

        sut.barrierTouchEnded(at: CGPoint(x: 100, y: 70))

        expect(sut.isDismissing) == false
        expect(sut.parent) === parent
      }
      it("ignores a second tap while the first is still dismissing") {
        let sut = makeSUT(dismissesOnBackgroundTap: true)
        let parent = SKNode()
        sut.present(in: parent, animated: false)
        sut.barrierTouchEnded(at: CGPoint(x: 0, y: 280))

        sut.barrierTouchEnded(at: CGPoint(x: 0, y: 280))

        expect(parent.children.count) == 1
      }
    } // context("background tap")
  }
}
