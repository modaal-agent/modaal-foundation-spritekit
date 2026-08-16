// Copyright (c) 2026 Modaal.dev
// Licensed under the MIT License. See LICENSE file for details.

@testable import ModaalSpriteKitSupport
import Nimble
import Quick
import SpriteKit
import UIKit

final class ProgressBarNodeSpec: QuickSpec {
  static override func spec() {
    let size = CGSize(width: 200, height: 20)
    let caps = UIEdgeInsets(top: 0, left: 6, bottom: 0, right: 6)

    func makeSUT(fillInset: CGFloat = 0) -> ProgressBarNode {
      ProgressBarNode(
        trackTexture: makeFlatTexture(size: CGSize(width: 20, height: 20)),
        trackCapInsets: caps,
        fillTexture: makeFlatTexture(size: CGSize(width: 20, height: 20), color: .rgb(0, 255, 0)),
        fillCapInsets: caps,
        size: size,
        fillInset: fillInset)
    }

    context("construction") {
      it("starts empty") {
        let sut = makeSUT()
        expect(sut.progress) == 0
        expect(sut.revealedWidth) == 0
      }

      it("insets the fill inside the track on both axes") {
        expect(makeSUT().fillWidth) == 200
        expect(makeSUT(fillInset: 3).fillWidth) == 194
      }
    } // context("construction")

    context("setting progress") {
      it("stores what it was given") {
        // The bar this replaces never assigned its own progress property, so
        // it read back as zero however full it was drawn.
        let sut = makeSUT()
        sut.setProgress(0.35)
        expect(sut.progress).to(beCloseTo(0.35))
      }

      it("clamps to 0...1") {
        let sut = makeSUT()

        sut.setProgress(1.4)
        expect(sut.progress) == 1

        sut.setProgress(-0.2)
        expect(sut.progress) == 0
      }

      it("reveals the fill in proportion, at both extremes") {
        // The extremes are where an off-by-a-cap-width lands: a bar that
        // reveals the track's width rather than the fill's overshoots by the
        // inset at full, and one that starts from the first cap never reaches
        // empty.
        let sut = makeSUT(fillInset: 4)

        sut.setProgress(1)
        expect(sut.revealedWidth) == 192

        sut.setProgress(0.5)
        expect(sut.revealedWidth) == 96

        sut.setProgress(0)
        expect(sut.revealedWidth) == 0
      }

      it("ignores a set that changes nothing") {
        let sut = makeSUT()
        sut.setProgress(0.5)

        sut.setProgress(0.5, animated: true)

        expect(sut.isRevealAnimating) == false
      }
    } // context("setting progress")

    context("animated changes") {
      it("moves the reveal over time while reporting the new value at once") {
        // `progress` is what the bar means; the animation is only how it
        // catches up. A caller that reads the property back straight after
        // setting it must not see the old value.
        let sut = makeSUT()

        sut.setProgress(1, animated: true)

        expect(sut.progress) == 1
        expect(sut.revealedWidth) == 0
        expect(sut.isRevealAnimating) == true
      }

      it("jumps when the duration is zero") {
        let sut = makeSUT()
        sut.animationDuration = 0

        sut.setProgress(1, animated: true)

        expect(sut.revealedWidth) == 200
      }

      it("replaces an animation already in flight") {
        // Two calls in one frame — a download reporting twice — must not leave
        // two reveal actions racing each other.
        let sut = makeSUT()

        sut.setProgress(0.5, animated: true)
        sut.setProgress(0.9, animated: true)

        expect(sut.progress).to(beCloseTo(0.9))
        expect(sut.isRevealAnimating) == true
      }
    } // context("animated changes")

    context("accessibility") {
      it("is an element, because a readout is interface") {
        let sut = makeSUT()
        expect(sut.isAccessibilityElement) == true
      }

      it("carries no trait — there is nothing here to adjust") {
        expect(makeSUT().accessibilityTraits) == UIAccessibilityTraits.none
      }

      it("reads its value as a percentage") {
        let sut = makeSUT()
        sut.setProgress(0.42)
        expect(sut.accessibilityValue) == "42%"
      }

      it("carries an automation identifier") {
        let sut = makeSUT()
        sut.accessibilityIdentifier = "download.progress"
        expect(sut.accessibilityIdentifier) == "download.progress"
      }

      it("has no frame off screen — there is no screen to be in") {
        expect(makeSUT().accessibilityFrame) == .zero
      }
    } // context("accessibility")
  }
}
