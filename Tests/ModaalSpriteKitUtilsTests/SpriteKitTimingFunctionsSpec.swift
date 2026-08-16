// Copyright (c) 2026 Modaal.dev
// Licensed under the MIT License. See LICENSE file for details.

@testable import ModaalSpriteKitUtils
import Nimble
import Quick
import SpriteKit

final class SpriteKitTimingFunctionsSpec: QuickSpec {
  static override func spec() {
    // A timing function that misses `f(0) == 0` or `f(1) == 1` makes every
    // action using it jump on its first or last frame. Curves are easy to
    // mistranscribe in a way that still looks plausible on paper, so every
    // shipped curve is pinned here rather than trusted.
    let boundedCurves: [(name: String, function: SKActionTimingFunction)] = [
      ("easeLinear", SpriteKitTimingFunctions.easeLinear),
      ("easeInQuad", SpriteKitTimingFunctions.easeInQuad),
      ("easeOutQuad", SpriteKitTimingFunctions.easeOutQuad),
      ("easeInOutQuad", SpriteKitTimingFunctions.easeInOutQuad),
      ("easeInCubic", SpriteKitTimingFunctions.easeInCubic),
      ("easeOutCubic", SpriteKitTimingFunctions.easeOutCubic),
      ("easeInOutCubic", SpriteKitTimingFunctions.easeInOutCubic),
      ("easeInQuart", SpriteKitTimingFunctions.easeInQuart),
      ("easeOutQuart", SpriteKitTimingFunctions.easeOutQuart),
      ("easeInOutQuart", SpriteKitTimingFunctions.easeInOutQuart),
      ("easeInQuint", SpriteKitTimingFunctions.easeInQuint),
      ("easeOutQuint", SpriteKitTimingFunctions.easeOutQuint),
      ("easeInOutQuint", SpriteKitTimingFunctions.easeInOutQuint),
      ("easeInSine", SpriteKitTimingFunctions.easeInSine),
      ("easeOutSine", SpriteKitTimingFunctions.easeOutSine),
      ("easeInOutSine", SpriteKitTimingFunctions.easeInOutSine),
    ]

    let elasticCurves: [(name: String, function: SKActionTimingFunction)] = [
      ("easeInElastic", SpriteKitTimingFunctions.easeInElastic),
      ("easeOutElastic", SpriteKitTimingFunctions.easeOutElastic),
      ("easeInOutElastic", SpriteKitTimingFunctions.easeInOutElastic),
    ]

    // Overshoot outside `0...1` like elastic, so they share its exemptions.
    let backCurves: [(name: String, function: SKActionTimingFunction)] = [
      ("easeInBack", SpriteKitTimingFunctions.easeInBack),
      ("easeOutBack", SpriteKitTimingFunctions.easeOutBack),
      ("easeInOutBack", SpriteKitTimingFunctions.easeInOutBack),
    ]

    // Bounded like the plain curves, but rebounding, so not monotonic.
    let bounceCurves: [(name: String, function: SKActionTimingFunction)] = [
      ("easeInBounce", SpriteKitTimingFunctions.easeInBounce),
      ("easeOutBounce", SpriteKitTimingFunctions.easeOutBounce),
      ("easeInOutBounce", SpriteKitTimingFunctions.easeInOutBounce),
    ]

    let allCurves = boundedCurves + elasticCurves + backCurves + bounceCurves

    context("every curve") {
      it("starts at 0 and ends at 1") {
        for curve in allCurves {
          expect(curve.function(0)).to(beCloseTo(0, within: 0.0001), description: "\(curve.name)(0)")
          expect(curve.function(1)).to(beCloseTo(1, within: 0.0001), description: "\(curve.name)(1)")
        }
      }
      it("produces finite values across the whole domain") {
        for curve in allCurves {
          for step in 0...100 {
            let t = Float(step) / 100
            let value = curve.function(t)
            expect(value.isFinite) == true
            expect(value.isNaN) == false
          }
        }
      }
    } // context("every curve")

    context("bounded curves") {
      it("stay within 0...1") {
        for curve in boundedCurves + bounceCurves {
          for step in 0...100 {
            let t = Float(step) / 100
            let value = curve.function(t)
            expect(value) >= -0.0001
            expect(value) <= 1.0001
          }
        }
      }
      it("increase monotonically") {
        // Bounce is deliberately absent: rebounding is its effect.
        for curve in boundedCurves {
          var previous = curve.function(0)
          for step in 1...100 {
            let value = curve.function(Float(step) / 100)
            expect(value) >= previous - 0.0001
            previous = value
          }
        }
      }
    } // context("bounded curves")

    context("curve shapes") {
      it("eases in below the diagonal") {
        // An ease-in lags a linear ramp for the whole of its run.
        let easeIn = [
          SpriteKitTimingFunctions.easeInQuad,
          SpriteKitTimingFunctions.easeInCubic,
          SpriteKitTimingFunctions.easeInQuart,
          SpriteKitTimingFunctions.easeInQuint,
          SpriteKitTimingFunctions.easeInSine,
          SpriteKitTimingFunctions.easeInBack,
          SpriteKitTimingFunctions.easeInBounce,
        ]
        for curve in easeIn {
          expect(curve(0.25)) < 0.25
          expect(curve(0.5)) < 0.5
          expect(curve(0.75)) < 0.75
        }
      }
      it("eases out above the diagonal") {
        let easeOut = [
          SpriteKitTimingFunctions.easeOutQuad,
          SpriteKitTimingFunctions.easeOutCubic,
          SpriteKitTimingFunctions.easeOutQuart,
          SpriteKitTimingFunctions.easeOutQuint,
          SpriteKitTimingFunctions.easeOutSine,
          SpriteKitTimingFunctions.easeOutBack,
          SpriteKitTimingFunctions.easeOutBounce,
        ]
        for curve in easeOut {
          expect(curve(0.25)) > 0.25
          expect(curve(0.5)) > 0.5
          expect(curve(0.75)) > 0.75
        }
      }
      it("crosses the midpoint at the midpoint when easing both ways") {
        // The two halves of an in-out curve must meet: a discontinuity here is
        // a visible jolt halfway through the action.
        let easeInOut = [
          SpriteKitTimingFunctions.easeInOutQuad,
          SpriteKitTimingFunctions.easeInOutCubic,
          SpriteKitTimingFunctions.easeInOutQuart,
          SpriteKitTimingFunctions.easeInOutQuint,
          SpriteKitTimingFunctions.easeInOutSine,
          SpriteKitTimingFunctions.easeInOutBack,
          SpriteKitTimingFunctions.easeInOutBounce,
        ]
        for curve in easeInOut {
          expect(curve(0.5)).to(beCloseTo(0.5, within: 0.0001))
          expect(curve(0.4999)).to(beCloseTo(curve(0.5001), within: 0.01))
        }
      }
      it("keeps linear linear") {
        expect(SpriteKitTimingFunctions.easeLinear(0.25)) == 0.25
        expect(SpriteKitTimingFunctions.easeLinear(0.75)) == 0.75
      }
    } // context("curve shapes")

    context("elastic curves") {
      it("rises above 1 partway through, by design") {
        var maximum: Float = 0
        for step in 0...100 {
          maximum = max(maximum, SpriteKitTimingFunctions.easeOutElastic(Float(step) / 100))
        }
        expect(maximum) > 1
      }
      it("winds up below zero on the way in") {
        var minimum: Float = 0
        for step in 0...100 {
          minimum = min(minimum, SpriteKitTimingFunctions.easeInElastic(Float(step) / 100))
        }
        expect(minimum) < 0
      }
    } // context("elastic curves")

    context("back curves") {
      it("overshoots the end before settling onto it") {
        var maximum: Float = 0
        for step in 0...100 {
          maximum = max(maximum, SpriteKitTimingFunctions.easeOutBack(Float(step) / 100))
        }
        expect(maximum) > 1
      }
      it("pulls back below zero on the way in") {
        var minimum: Float = 0
        for step in 0...100 {
          minimum = min(minimum, SpriteKitTimingFunctions.easeInBack(Float(step) / 100))
        }
        expect(minimum) < 0
      }
    } // context("back curves")

    context("bounce curves") {
      it("reaches the end early, then rebounds off it") {
        // The first arc touches 1 at t = 1/2.75, then the curve falls back to
        // 0.75 before climbing again. That rebound is the curve's shape, not
        // a failure to reach the endpoint, which the `f(1) == 1` test covers.
        expect(SpriteKitTimingFunctions.easeOutBounce(1 / 2.75)).to(beCloseTo(1, within: 0.001))
        expect(SpriteKitTimingFunctions.easeOutBounce(1.5 / 2.75)).to(beCloseTo(0.75, within: 0.001))
      }
      it("mirrors the out curve on the way in") {
        for step in 0...100 {
          let t = Float(step) / 100
          expect(SpriteKitTimingFunctions.easeInBounce(t))
            .to(beCloseTo(1 - SpriteKitTimingFunctions.easeOutBounce(1 - t), within: 0.0001))
        }
      }
    } // context("bounce curves")

    context("applied to an action") {
      it("returns a copy, leaving the original untimed") {
        let original = SKAction.fadeIn(withDuration: 1)
        let eased = original.withTimingFunction(SpriteKitTimingFunctions.easeOutQuad)
        expect(eased) !== original
      }
    } // context("applied to an action")
  }
}
