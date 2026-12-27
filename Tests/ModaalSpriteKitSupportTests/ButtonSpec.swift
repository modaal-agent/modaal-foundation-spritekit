// Copyright (c) 2026 Modaal.dev
// Licensed under the MIT License. See LICENSE file for details.

@testable import ModaalSpriteKitSupport
import Nimble
import Quick
import SpriteKit
import UIKit

final class ButtonSpec: QuickSpec {
  static override func spec() {
    let size = CGSize(width: 100, height: 50)
    let inside = CGPoint.zero
    let outside = CGPoint(x: 500, y: 500)

    func makeSUT(action: @escaping () -> Void = {}) -> Button {
      Button(texture: nil, size: size, action: action)
    }

    context("construction") {
      it("takes touches") {
        expect(makeSUT().isUserInteractionEnabled) == true
      }
      it("starts in the normal state") {
        expect(makeSUT().state) == .normal
        expect(makeSUT().isEnabled) == true
      }
      it("registers as an accessibility element with the button trait") {
        // Sprites are invisible to VoiceOver and to UI automation unless the
        // node opts in; a control that does not is unreachable interface.
        let sut = makeSUT()
        expect(sut.isAccessibilityElement) == true
        expect(sut.accessibilityTraits.contains(.button)) == true
      }
      it("carries an automation identifier") {
        let sut = makeSUT()
        sut.accessibilityIdentifier = "settings.close"
        expect(sut.accessibilityIdentifier) == "settings.close"
      }
    } // context("construction")

    context("accessibility frame") {
      it("is zero off screen — there is no screen to be in") {
        expect(makeSUT().accessibilityFrame) == .zero
      }
      it("reports the touch area in screen coordinates when presented") {
        let hostSize = CGSize(width: 320, height: 480)
        let view = SKView(frame: CGRect(origin: .zero, size: hostSize))
        let window = UIWindow(frame: CGRect(origin: .zero, size: hostSize))
        window.addSubview(view)
        window.isHidden = false
        let scene = SKScene(size: hostSize)
        scene.scaleMode = .resizeFill
        view.presentScene(scene)

        let sut = makeSUT()
        sut.position = CGPoint(x: 160, y: 240)
        scene.addChild(sut)

        // The 100x50 hit area centred on (160, 240) spans (110, 215)-(210, 265)
        // in the scene; view coordinates flip y, so the top edge lands at
        // 480 - 265 = 215.
        let frame = sut.accessibilityFrame
        expect(frame.origin.x).to(beCloseTo(110))
        expect(frame.origin.y).to(beCloseTo(215))
        expect(frame.width).to(beCloseTo(100))
        expect(frame.height).to(beCloseTo(50))
        _ = window
      }
    } // context("accessibility frame")

    context("a tap") {
      it("highlights on press and fires on release inside") {
        var fired = 0
        let sut = makeSUT { fired += 1 }
        let touch = UITouch()

        sut.pressBegan(touch: touch, at: inside)
        expect(sut.state) == .highlighted

        sut.pressEnded(touch: touch, at: inside)
        expect(sut.state) == .normal
        expect(fired) == 1
      }
      it("ignores a press that starts outside the hit area") {
        var fired = 0
        let sut = makeSUT { fired += 1 }
        let touch = UITouch()

        sut.pressBegan(touch: touch, at: outside)
        sut.pressEnded(touch: touch, at: inside)

        expect(sut.state) == .normal
        expect(fired) == 0
      }
      it("does not fire when the touch lifts outside") {
        var fired = 0
        let sut = makeSUT { fired += 1 }
        let touch = UITouch()

        sut.pressBegan(touch: touch, at: inside)
        sut.pressEnded(touch: touch, at: outside)

        expect(fired) == 0
        expect(sut.state) == .normal
      }
      it("does not fire when cancelled") {
        var fired = 0
        let sut = makeSUT { fired += 1 }
        let touch = UITouch()

        sut.pressBegan(touch: touch, at: inside)
        sut.pressCancelled(touch: touch)

        expect(fired) == 0
        expect(sut.state) == .normal
      }
    } // context("a tap")

    context("dragging") {
      it("un-highlights on the way out and re-highlights on the way back") {
        // The platform behaviour people expect from every other button.
        var fired = 0
        let sut = makeSUT { fired += 1 }
        let touch = UITouch()

        sut.pressBegan(touch: touch, at: inside)
        sut.pressMoved(touch: touch, to: outside)
        expect(sut.state) == .normal

        sut.pressMoved(touch: touch, to: inside)
        expect(sut.state) == .highlighted

        sut.pressEnded(touch: touch, at: inside)
        expect(fired) == 1
      }
    } // context("dragging")

    context("multi-touch") {
      it("tracks the touch that started the press, by identity") {
        // `touches.first` — the obvious spelling — lets a second finger
        // landing anywhere cancel or trigger a press it had nothing to do
        // with.
        var fired = 0
        let sut = makeSUT { fired += 1 }
        let first = UITouch()
        let second = UITouch()

        sut.pressBegan(touch: first, at: inside)
        sut.pressBegan(touch: second, at: inside)
        sut.pressMoved(touch: second, to: outside)

        expect(sut.state) == .highlighted

        sut.pressEnded(touch: second, at: outside)
        expect(fired) == 0
        expect(sut.state) == .highlighted

        sut.pressEnded(touch: first, at: inside)
        expect(fired) == 1
      }
      it("accepts a new press once the tracked touch is gone") {
        var fired = 0
        let sut = makeSUT { fired += 1 }
        let first = UITouch()
        let second = UITouch()

        sut.pressBegan(touch: first, at: inside)
        sut.pressEnded(touch: first, at: inside)
        sut.pressBegan(touch: second, at: inside)
        sut.pressEnded(touch: second, at: inside)

        expect(fired) == 2
      }
    } // context("multi-touch")

    context("disabled") {
      it("does not highlight or fire") {
        var fired = 0
        let sut = makeSUT { fired += 1 }
        sut.isEnabled = false
        let touch = UITouch()

        sut.pressBegan(touch: touch, at: inside)
        sut.pressEnded(touch: touch, at: inside)

        expect(sut.state) == .disabled
        expect(fired) == 0
      }
      it("comes back on re-enable") {
        let sut = makeSUT()
        sut.isEnabled = false

        sut.isEnabled = true

        expect(sut.state) == .normal
        expect(sut.isEnabled) == true
      }
      it("leaves the accessibility tree while disabled") {
        // The stored property must be assigned, not answered from a computed
        // override — SpriteKit's container reads the stored value when it
        // collects the scene's elements, so an override is never consulted.
        let sut = makeSUT()

        sut.isEnabled = false
        expect(sut.isAccessibilityElement) == false

        sut.isEnabled = true
        expect(sut.isAccessibilityElement) == true
      }
      it("takes its title with it") {
        // A title is text in its own right. Left behind, it would be read out
        // where the button was.
        let sut = makeSUT()
        sut.addChild(ThemedLabel("Play", font: .systemFont(ofSize: 17), color: .white))
        expect(sut.accessibilityElementsHidden) == false

        sut.isEnabled = false
        expect(sut.accessibilityElementsHidden) == true

        sut.isEnabled = true
        expect(sut.accessibilityElementsHidden) == false
      }
    } // context("disabled")

    context("touchBounds") {
      it("defaults to the sprite's own frame") {
        let sut = makeSUT()
        let touch = UITouch()

        // Just inside the default 100x50 frame centred on the anchor point.
        sut.pressBegan(touch: touch, at: CGPoint(x: 49, y: 24))
        expect(sut.state) == .highlighted
      }
      it("can be widened to give small artwork a finger-sized target") {
        var fired = 0
        let sut = makeSUT { fired += 1 }
        sut.touchBounds = CGRect(x: -100, y: -100, width: 200, height: 200)
        let touch = UITouch()

        let outsideArtworkInsideTarget = CGPoint(x: 80, y: 80)
        sut.pressBegan(touch: touch, at: outsideArtworkInsideTarget)
        sut.pressEnded(touch: touch, at: outsideArtworkInsideTarget)

        expect(fired) == 1
      }
      it("is where touches reach the button, beyond its artwork too") {
        let sut = makeSUT()
        let above = CGPoint(x: 0, y: 80)
        expect(isTouched(sut, at: above)) == false

        sut.touchBounds = CGRect(x: -100, y: -100, width: 200, height: 200)
        expect(isTouched(sut, at: above)) == true
        expect(isTouched(sut, at: CGPoint(x: 0, y: 101))) == false

        // Off centre, and in place of the area before.
        sut.touchBounds = CGRect(x: -50, y: -100, width: 100, height: 125)
        expect(isTouched(sut, at: CGPoint(x: 0, y: -99))) == true
        expect(isTouched(sut, at: above)) == false

        sut.touchBounds = nil
        expect(isTouched(sut, at: CGPoint(x: 0, y: -99))) == false
        expect(isTouched(sut, at: inside)) == true
      }
    } // context("touchBounds")

    context("state publisher") {
      it("emits each distinct transition once") {
        let sut = makeSUT()
        var received = [Button.State]()
        let cancellable = sut.statePublisher.sink { received.append($0) }
        let touch = UITouch()

        sut.pressBegan(touch: touch, at: inside)
        sut.pressMoved(touch: touch, to: inside)
        sut.pressEnded(touch: touch, at: inside)

        expect(received) == [.highlighted, .normal]
        cancellable.cancel()
      }
    } // context("state publisher")

    context("resizeMode") {
      it("runs a scale action while highlighted") {
        let sut = makeSUT()
        sut.resizeMode = .onHighlight(scale: 1.2)
        let touch = UITouch()

        sut.pressBegan(touch: touch, at: inside)

        expect(sut.action(forKey: "ModaalSpriteKitSupport.Button.scale")).toNot(beNil())
      }
      it("stays put when there is no resize mode") {
        let sut = makeSUT()
        let touch = UITouch()

        sut.pressBegan(touch: touch, at: inside)

        expect(sut.action(forKey: "ModaalSpriteKitSupport.Button.scale")).to(beNil())
      }
    } // context("resizeMode")

    context("shadow") {
      it("hides the shadow while pressed, when asked to") {
        let sut = makeSUT()
        let shadow = SKSpriteNode()
        sut.backgroundShadow = shadow
        sut.hidesShadowOnHighlighted = true
        let touch = UITouch()

        sut.pressBegan(touch: touch, at: inside)
        expect(shadow.isHidden) == true

        sut.pressEnded(touch: touch, at: inside)
        expect(shadow.isHidden) == false
      }
      it("leaves the shadow alone by default") {
        let sut = makeSUT()
        let shadow = SKSpriteNode()
        sut.backgroundShadow = shadow
        let touch = UITouch()

        sut.pressBegan(touch: touch, at: inside)

        expect(shadow.isHidden) == false
      }
    } // context("shadow")
  }
}
