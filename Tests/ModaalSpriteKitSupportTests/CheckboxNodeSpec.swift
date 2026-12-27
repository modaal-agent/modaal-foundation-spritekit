// Copyright (c) 2026 Modaal.dev
// Licensed under the MIT License. See LICENSE file for details.

@testable import ModaalSpriteKitSupport
import Combine
import Nimble
import Quick
import SpriteKit
import UIKit

final class CheckboxNodeSpec: QuickSpec {
  static override func spec() {
    let size = CGSize(width: 44, height: 44)
    let inside = CGPoint.zero
    let outside = CGPoint(x: 500, y: 500)

    // Three distinct textures, built here rather than shared across the spec:
    // which one is drawn is the assertion, and the node holds them, so the
    // tests compare against its own references instead of captured ones.
    func makeSUT(triState: Bool = true) -> CheckboxNode {
      CheckboxNode(
        uncheckedTexture: makeFlatTexture(color: .rgb(60, 60, 60)),
        checkedTexture: makeFlatTexture(color: .rgb(0, 200, 0)),
        mixedTexture: triState ? makeFlatTexture(color: .rgb(255, 200, 0)) : nil,
        size: size)
    }

    context("construction") {
      it("takes touches") {
        expect(makeSUT().isUserInteractionEnabled) == true
      }
      it("starts unchecked, drawing the unchecked artwork") {
        let sut = makeSUT()
        expect(sut.state) == .unchecked
        expect(sut.isEnabled) == true
        expect(sut.texture) === sut.uncheckedTexture
      }
      it("registers as a button accessibility element") {
        let sut = makeSUT()
        expect(sut.isAccessibilityElement) == true
        expect(sut.accessibilityTraits.contains(.button)) == true
      }
      it("carries an automation identifier") {
        let sut = makeSUT()
        sut.accessibilityIdentifier = "settings.music"
        expect(sut.accessibilityIdentifier) == "settings.music"
      }
    } // context("construction")

    context("tapping") {
      it("cycles unchecked to checked and back") {
        let sut = makeSUT()
        let touch = UITouch()

        sut.pressBegan(touch: touch, at: inside)
        sut.pressEnded(touch: touch, at: inside)
        expect(sut.state) == .checked
        expect(sut.texture) === sut.checkedTexture

        let second = UITouch()
        sut.pressBegan(touch: second, at: inside)
        sut.pressEnded(touch: second, at: inside)
        expect(sut.state) == .unchecked
        expect(sut.texture) === sut.uncheckedTexture
      }
      it("resolves mixed to checked rather than cycling on") {
        // A tap on a partly-selected row selects all of it. `setState(.mixed)`
        // is the only way back into `mixed`.
        let sut = makeSUT()
        sut.setState(.mixed)
        let touch = UITouch()

        sut.pressBegan(touch: touch, at: inside)
        sut.pressEnded(touch: touch, at: inside)

        expect(sut.state) == .checked
      }
      it("notifies on a tap") {
        let sut = makeSUT()
        var received = [CheckboxNode.CheckState]()
        let cancellable = sut.statePublisher.dropFirst().sink { received.append($0) }
        let touch = UITouch()

        sut.pressBegan(touch: touch, at: inside)
        sut.pressEnded(touch: touch, at: inside)

        expect(received) == [.checked]
        cancellable.cancel()
      }
      it("ignores a press that starts outside the hit area") {
        let sut = makeSUT()
        let touch = UITouch()

        sut.pressBegan(touch: touch, at: outside)
        sut.pressEnded(touch: touch, at: outside)

        expect(sut.state) == .unchecked
      }
      it("does not toggle when the finger lifts outside") {
        // Dragging off a control and releasing cancels the press, which is the
        // platform's undo for a mis-tap.
        let sut = makeSUT()
        let touch = UITouch()

        sut.pressBegan(touch: touch, at: inside)
        sut.pressEnded(touch: touch, at: outside)

        expect(sut.state) == .unchecked
      }
      it("does not toggle when the press is cancelled") {
        let sut = makeSUT()
        let touch = UITouch()

        sut.pressBegan(touch: touch, at: inside)
        sut.pressCancelled(touch: touch)

        expect(sut.state) == .unchecked
      }
    } // context("tapping")

    context("multi-touch") {
      it("tracks the touch that began the press, by identity") {
        let sut = makeSUT()
        let first = UITouch()
        let second = UITouch()

        sut.pressBegan(touch: first, at: inside)
        sut.pressBegan(touch: second, at: inside)
        sut.pressEnded(touch: second, at: inside)

        expect(sut.state) == .unchecked

        sut.pressEnded(touch: first, at: inside)
        expect(sut.state) == .checked
      }
    } // context("multi-touch")

    context("the third state") {
      it("draws the mixed artwork when one was supplied") {
        let sut = makeSUT()
        sut.setState(.mixed)
        expect(sut.texture) === sut.mixedTexture
      }
      it("falls back to the unchecked artwork on a two-state control") {
        // `state` and `accessibilityValue` still report `mixed`; the checked
        // picture would contradict them.
        let sut = makeSUT(triState: false)
        sut.setState(.mixed)

        expect(sut.texture) === sut.uncheckedTexture
        expect(sut.accessibilityValue) == "mixed"
      }
    } // context("the third state")

    context("setState") {
      it("stays quiet by default, so seeding does not echo") {
        let sut = makeSUT()
        var received = [CheckboxNode.CheckState]()
        let cancellable = sut.statePublisher.dropFirst().sink { received.append($0) }

        sut.setState(.checked)

        expect(received).to(beEmpty())
        expect(sut.state) == .checked
        cancellable.cancel()
      }
      it("notifies when asked") {
        let sut = makeSUT()
        var received = [CheckboxNode.CheckState]()
        let cancellable = sut.statePublisher.dropFirst().sink { received.append($0) }

        sut.setState(.mixed, notify: true)

        expect(received) == [.mixed]
        cancellable.cancel()
      }
      it("replays the current state to a new subscriber") {
        let sut = makeSUT()
        sut.setState(.checked)
        var received = [CheckboxNode.CheckState]()
        let cancellable = sut.statePublisher.sink { received.append($0) }

        expect(received) == [.checked]
        cancellable.cancel()
      }
      it("says nothing when set to the state it is already in") {
        let sut = makeSUT()
        var received = [CheckboxNode.CheckState]()
        let cancellable = sut.statePublisher.dropFirst().sink { received.append($0) }

        sut.setState(.unchecked, notify: true)

        expect(received).to(beEmpty())
        cancellable.cancel()
      }
    } // context("setState")

    context("disabled") {
      it("ignores touches") {
        let sut = makeSUT()
        sut.isEnabled = false
        let touch = UITouch()

        sut.pressBegan(touch: touch, at: inside)
        sut.pressEnded(touch: touch, at: inside)

        expect(sut.state) == .unchecked
      }
      it("drops a press in progress") {
        let sut = makeSUT()
        let touch = UITouch()
        sut.pressBegan(touch: touch, at: inside)

        sut.isEnabled = false
        sut.pressEnded(touch: touch, at: inside)

        expect(sut.state) == .unchecked
      }
      it("leaves the accessibility tree while disabled") {
        let sut = makeSUT()

        sut.isEnabled = false
        expect(sut.isAccessibilityElement) == false
        expect(sut.accessibilityElementsHidden) == true

        sut.isEnabled = true
        expect(sut.isAccessibilityElement) == true
        expect(sut.accessibilityElementsHidden) == false
      }
      it("keeps its state and its artwork") {
        // A disabled control still shows the player what the setting is.
        let sut = makeSUT()
        sut.setState(.checked)

        sut.isEnabled = false

        expect(sut.state) == .checked
        expect(sut.texture) === sut.checkedTexture
      }
    } // context("disabled")

    context("VoiceOver") {
      it("reads the state as its value") {
        let sut = makeSUT()
        expect(sut.accessibilityValue) == "unchecked"

        sut.setState(.checked)
        expect(sut.accessibilityValue) == "checked"

        sut.setState(.mixed)
        expect(sut.accessibilityValue) == "mixed"
      }
      it("reads the value it was assigned, for an app in another language") {
        let sut = makeSUT()

        sut.accessibilityValue = "aus"
        expect(sut.accessibilityValue) == "aus"

        sut.accessibilityValue = nil
        expect(sut.accessibilityValue) == "unchecked"
      }
      it("carries the selected trait only while checked") {
        let sut = makeSUT()
        expect(sut.accessibilityTraits.contains(.selected)) == false

        sut.setState(.checked)
        expect(sut.accessibilityTraits.contains(.selected)) == true

        sut.setState(.unchecked)
        expect(sut.accessibilityTraits.contains(.selected)) == false
      }
      it("toggles on activation, and notifies") {
        let sut = makeSUT()
        var received = [CheckboxNode.CheckState]()
        let cancellable = sut.statePublisher.dropFirst().sink { received.append($0) }

        expect(sut.accessibilityActivate()) == true

        expect(sut.state) == .checked
        expect(received) == [.checked]
        cancellable.cancel()
      }
      it("refuses activation while disabled") {
        let sut = makeSUT()
        sut.isEnabled = false

        expect(sut.accessibilityActivate()) == false
        expect(sut.state) == .unchecked
      }
      it("has a zero frame off screen") {
        expect(makeSUT().accessibilityFrame) == .zero
      }
    } // context("VoiceOver")

    context("touchBounds") {
      it("can be widened to give small artwork a comfortable target") {
        let sut = makeSUT()
        sut.touchBounds = CGRect(x: -60, y: -60, width: 120, height: 120)
        let touch = UITouch()

        sut.pressBegan(touch: touch, at: CGPoint(x: 50, y: 50))
        sut.pressEnded(touch: touch, at: CGPoint(x: 50, y: 50))

        expect(sut.state) == .checked
      }
      it("is where touches reach the box, beyond its artwork too") {
        let sut = makeSUT()
        expect(isTouched(sut, at: CGPoint(x: 50, y: 50))) == false

        sut.touchBounds = CGRect(x: -60, y: -60, width: 120, height: 120)
        expect(isTouched(sut, at: CGPoint(x: 50, y: 50))) == true
      }
    } // context("touchBounds")
  }
}
