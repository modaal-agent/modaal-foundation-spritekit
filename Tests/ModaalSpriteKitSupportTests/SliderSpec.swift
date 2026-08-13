// Copyright (c) 2026 Modaal.dev
// Licensed under the MIT License. See LICENSE file for details.

@testable import ModaalSpriteKitSupport
import Combine
import Nimble
import Quick
import SpriteKit
import UIKit

final class SliderSpec: QuickSpec {
  static override func spec() {
    // A 200pt strip with a 26pt thumb: the thumb's centre travels the inner
    // 174pt, so x = -87 is value 0, x = +87 is value 1 and x = 0 is 0.5.
    let size = CGSize(width: 200, height: 44)
    let thumbDiameter: CGFloat = 26
    let leftEnd = CGPoint(x: -87, y: 0)
    let rightEnd = CGPoint(x: 87, y: 0)
    let centre = CGPoint.zero
    let outside = CGPoint(x: 500, y: 500)

    func makeSUT(value: CGFloat = 0) -> Slider {
      Slider(
        size: size,
        trackHeight: 4,
        thumbDiameter: thumbDiameter,
        trackColor: .gray,
        fillColor: .blue,
        thumbColor: .white,
        value: value)
    }

    context("construction") {
      it("takes touches") {
        expect(makeSUT().isUserInteractionEnabled) == true
      }
      it("starts in the normal state") {
        expect(makeSUT().state) == .normal
        expect(makeSUT().isEnabled) == true
      }
      it("clamps the initial value") {
        expect(makeSUT(value: -0.5).value) == 0
        expect(makeSUT(value: 1.5).value) == 1
        expect(makeSUT(value: 0.35).value) == 0.35
      }
      it("registers as an adjustable accessibility element") {
        // `.adjustable` is what gives the control increment / decrement
        // rather than a single activation.
        let sut = makeSUT()
        expect(sut.isAccessibilityElement) == true
        expect(sut.accessibilityTraits.contains(.adjustable)) == true
      }
      it("carries an automation identifier") {
        let sut = makeSUT()
        sut.accessibilityIdentifier = "settings.volume"
        expect(sut.accessibilityIdentifier) == "settings.volume"
      }
    } // context("construction")

    context("tap-to-jump") {
      it("moves the value to the touch and begins a drag") {
        let sut = makeSUT()
        let touch = UITouch()

        sut.pressBegan(touch: touch, at: centre)

        expect(sut.state) == .dragging
        expect(sut.value).to(beCloseTo(0.5))
      }
      it("ignores a press that starts outside the hit area") {
        let sut = makeSUT(value: 0.25)
        let touch = UITouch()

        sut.pressBegan(touch: touch, at: outside)

        expect(sut.state) == .normal
        expect(sut.value) == 0.25
      }
    } // context("tap-to-jump")

    context("dragging") {
      it("emits every intermediate value, not just the release") {
        // A volume slider that only commits on lift cannot be heard being
        // adjusted.
        let sut = makeSUT()
        var received = [CGFloat]()
        let cancellable = sut.valuePublisher.dropFirst().sink { received.append($0) }
        let touch = UITouch()

        sut.pressBegan(touch: touch, at: leftEnd)
        sut.pressMoved(touch: touch, to: centre)
        sut.pressMoved(touch: touch, to: rightEnd)
        sut.pressEnded(touch: touch, at: rightEnd)

        expect(received.count) == 2
        expect(received.last).to(beCloseTo(1))
        cancellable.cancel()
      }
      it("keeps tracking when the finger leaves the strip vertically") {
        // Dragging above or below the strip and carrying on horizontally is
        // how every slider the player has used behaves.
        let sut = makeSUT()
        let touch = UITouch()

        sut.pressBegan(touch: touch, at: centre)
        sut.pressMoved(touch: touch, to: CGPoint(x: 87, y: 300))

        expect(sut.value).to(beCloseTo(1))
      }
      it("clamps at both ends of the travel") {
        let sut = makeSUT()
        let touch = UITouch()

        sut.pressBegan(touch: touch, at: centre)
        sut.pressMoved(touch: touch, to: CGPoint(x: 900, y: 0))
        expect(sut.value) == 1

        sut.pressMoved(touch: touch, to: CGPoint(x: -900, y: 0))
        expect(sut.value) == 0
      }
      it("returns to normal on release") {
        let sut = makeSUT()
        let touch = UITouch()

        sut.pressBegan(touch: touch, at: centre)
        sut.pressEnded(touch: touch, at: rightEnd)

        expect(sut.state) == .normal
        expect(sut.value).to(beCloseTo(1))
      }
      it("keeps the last value when cancelled") {
        // An incoming call cancels touches; the thumb must not stay stuck to
        // a finger that is gone.
        let sut = makeSUT()
        let touch = UITouch()

        sut.pressBegan(touch: touch, at: centre)
        sut.pressCancelled(touch: touch)

        expect(sut.state) == .normal
        expect(sut.value).to(beCloseTo(0.5))
      }
    } // context("dragging")

    context("multi-touch") {
      it("tracks the touch that began the drag, by identity") {
        let sut = makeSUT()
        let first = UITouch()
        let second = UITouch()

        sut.pressBegan(touch: first, at: leftEnd)
        sut.pressBegan(touch: second, at: rightEnd)
        sut.pressMoved(touch: second, to: rightEnd)

        expect(sut.value).to(beCloseTo(0))

        sut.pressMoved(touch: first, to: centre)
        expect(sut.value).to(beCloseTo(0.5))
      }
      it("accepts a new drag once the tracked touch is gone") {
        let sut = makeSUT()
        let first = UITouch()
        let second = UITouch()

        sut.pressBegan(touch: first, at: leftEnd)
        sut.pressEnded(touch: first, at: leftEnd)
        sut.pressBegan(touch: second, at: rightEnd)

        expect(sut.state) == .dragging
        expect(sut.value).to(beCloseTo(1))
      }
    } // context("multi-touch")

    context("disabled") {
      it("ignores touches") {
        let sut = makeSUT(value: 0.25)
        sut.isEnabled = false
        let touch = UITouch()

        sut.pressBegan(touch: touch, at: centre)

        expect(sut.state) == .disabled
        expect(sut.value) == 0.25
      }
      it("drops a drag in progress") {
        let sut = makeSUT()
        let touch = UITouch()
        sut.pressBegan(touch: touch, at: centre)

        sut.isEnabled = false
        sut.pressMoved(touch: touch, to: rightEnd)

        expect(sut.value).to(beCloseTo(0.5))
      }
      it("leaves the accessibility tree while disabled") {
        let sut = makeSUT()

        sut.isEnabled = false
        expect(sut.isAccessibilityElement) == false

        sut.isEnabled = true
        expect(sut.isAccessibilityElement) == true
      }
    } // context("disabled")

    context("setValue") {
      it("stays quiet by default, so seeding does not echo") {
        let sut = makeSUT()
        var received = [CGFloat]()
        let cancellable = sut.valuePublisher.dropFirst().sink { received.append($0) }

        sut.setValue(0.3)

        expect(received).to(beEmpty())
        expect(sut.value) == 0.3
        cancellable.cancel()
      }
      it("notifies when asked") {
        let sut = makeSUT()
        var received = [CGFloat]()
        let cancellable = sut.valuePublisher.dropFirst().sink { received.append($0) }

        sut.setValue(0.6, notify: true)

        expect(received) == [0.6]
        cancellable.cancel()
      }
      it("replays the current value to a new subscriber") {
        let sut = makeSUT(value: 0.4)
        var received = [CGFloat]()
        let cancellable = sut.valuePublisher.sink { received.append($0) }

        expect(received) == [0.4]
        cancellable.cancel()
      }
    } // context("setValue")

    context("VoiceOver") {
      it("reads the value as a percentage") {
        expect(makeSUT(value: 0.35).accessibilityValue) == "35%"
        expect(makeSUT(value: 1).accessibilityValue) == "100%"
      }
      it("moves a tenth of the range per swipe, and notifies") {
        let sut = makeSUT(value: 0.5)
        var received = [CGFloat]()
        let cancellable = sut.valuePublisher.dropFirst().sink { received.append($0) }

        sut.accessibilityIncrement()
        expect(sut.value).to(beCloseTo(0.6))

        sut.accessibilityDecrement()
        expect(sut.value).to(beCloseTo(0.5))

        expect(received.count) == 2
        cancellable.cancel()
      }
      it("clamps the swipes at the ends") {
        let sut = makeSUT(value: 1)
        sut.accessibilityIncrement()
        expect(sut.value) == 1

        let low = makeSUT(value: 0)
        low.accessibilityDecrement()
        expect(low.value) == 0
      }
      it("has a zero frame off screen") {
        expect(makeSUT().accessibilityFrame) == .zero
      }
    } // context("VoiceOver")

    context("touchBounds") {
      it("can be widened to give a thin strip a comfortable target") {
        let sut = makeSUT()
        sut.touchBounds = CGRect(x: -150, y: -150, width: 300, height: 300)
        let touch = UITouch()

        sut.pressBegan(touch: touch, at: CGPoint(x: 120, y: 120))

        expect(sut.state) == .dragging
        expect(sut.value) == 1
      }
    } // context("touchBounds")
  }
}
