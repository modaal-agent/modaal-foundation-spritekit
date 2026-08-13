// Copyright (c) 2026 Modaal.dev
// Licensed under the MIT License. See LICENSE file for details.

@testable import ModaalSpriteKitUtils
import CoreGraphics
import Nimble
import Quick
import SwiftUI

final class CoordinateArithmeticsSpec: QuickSpec {
  static override func spec() {
    context("CGSize") {
      it("composes component-wise with another size") {
        expect(CGSize(width: 3, height: 4) + CGSize(width: 1, height: 2)) == CGSize(width: 4, height: 6)
        expect(CGSize(width: 3, height: 4) - CGSize(width: 1, height: 2)) == CGSize(width: 2, height: 2)
        expect(CGSize(width: 3, height: 4) * CGSize(width: 2, height: 3)) == CGSize(width: 6, height: 12)
        expect(CGSize(width: 6, height: 12) / CGSize(width: 2, height: 3)) == CGSize(width: 3, height: 4)
      }
      it("composes with a scalar on every component") {
        expect(CGSize(2)) == CGSize(width: 2, height: 2)
        expect(CGSize(width: 3, height: 4) + 1) == CGSize(width: 4, height: 5)
        expect(CGSize(width: 3, height: 4) - 1) == CGSize(width: 2, height: 3)
        expect(CGSize(width: 3, height: 4) * 2) == CGSize(width: 6, height: 8)
        expect(CGSize(width: 3, height: 4) / 2) == CGSize(width: 1.5, height: 2)
      }
      it("mutates in place") {
        var sut = CGSize(width: 3, height: 4)
        sut += CGSize(width: 1, height: 1)
        expect(sut) == CGSize(width: 4, height: 5)
        sut -= 1
        expect(sut) == CGSize(width: 3, height: 4)
        sut *= 2
        expect(sut) == CGSize(width: 6, height: 8)
        sut /= 2
        expect(sut) == CGSize(width: 3, height: 4)
      }
      it("takes a normalized fraction of itself") {
        let sut = CGSize(width: 100, height: 200)
        expect(sut * UnitPoint.center) == CGSize(width: 50, height: 100)
        expect(UnitPoint.center * sut) == CGSize(width: 50, height: 100)
        expect(sut * UnitPoint.topLeading) == CGSize(width: 0, height: 0)
      }
      it("reads as a point") {
        expect(CGSize(width: 3, height: 4).asPoint) == CGPoint(x: 3, y: 4)
      }
    } // context("CGSize")

    context("CGPoint") {
      it("composes with points, sizes, and vectors") {
        expect(CGPoint(x: 3, y: 4) + CGPoint(x: 1, y: 2)) == CGPoint(x: 4, y: 6)
        expect(CGPoint(x: 3, y: 4) - CGPoint(x: 1, y: 2)) == CGPoint(x: 2, y: 2)
        expect(CGPoint(x: 3, y: 4) + CGVector(dx: 1, dy: 2)) == CGPoint(x: 4, y: 6)
      }
      it("adds a size on the matching axis") {
        // Regression: adding a size must advance y by the height, not by the
        // width — the two are equal in every square test fixture, which is how
        // this class of bug survives.
        expect(CGPoint(x: 0, y: 0) + CGSize(width: 10, height: 20)) == CGPoint(x: 10, y: 20)
        expect(CGPoint(x: 0, y: 0) - CGSize(width: 10, height: 20)) == CGPoint(x: -10, y: -20)
      }
      it("scales by scalars and normalized points") {
        expect(CGPoint(x: 3, y: 4) * 2) == CGPoint(x: 6, y: 8)
        expect(CGPoint(x: 3, y: 4) / 2) == CGPoint(x: 1.5, y: 2)
        expect(CGPoint(x: 100, y: 200) * UnitPoint.center) == CGPoint(x: 50, y: 100)
        expect(UnitPoint.center * CGPoint(x: 100, y: 200)) == CGPoint(x: 50, y: 100)
      }
      it("measures length") {
        expect(CGPoint(x: 3, y: 4).lengthSquared()) == 25
        expect(CGPoint(x: 3, y: 4).length()) == 5
      }
      it("measures distance between points") {
        expect(CGPoint(x: 1, y: 2).distance(to: CGPoint(x: 4, y: 6))) == 5
        expect(CGPoint(x: 4, y: 6).distance(to: CGPoint(x: 1, y: 2))) == 5
        expect(CGPoint(x: 1, y: 2).distance(to: CGPoint(x: 1, y: 2))) == 0
        expect(CGPoint(x: 1, y: 2).distanceSquared(to: CGPoint(x: 4, y: 6))) == 25
      }
      it("normalizes to a unit vector") {
        let sut = CGPoint(x: 3, y: 4).normalized()
        expect(sut.x).to(beCloseTo(0.6))
        expect(sut.y).to(beCloseTo(0.8))
        expect(sut.length()).to(beCloseTo(1))
      }
      it("normalizes the origin to zero rather than NaN") {
        // Dividing by a zero length would yield NaN coordinates that survive
        // straight into a node position, where they read as a vanished sprite.
        let sut = CGPoint.zero.normalized()
        expect(sut) == CGPoint.zero
        expect(sut.x.isNaN) == false
        expect(sut.y.isNaN) == false
      }
      it("compares on the pixel grid") {
        expect(CGPoint(x: 10.2, y: 20.1).isEqualRounded(to: CGPoint(x: 10.4, y: 19.9))) == true
        expect(CGPoint(x: 10.2, y: 20.1).isEqualRounded(to: CGPoint(x: 11.4, y: 20.1))) == false
      }
    } // context("CGPoint")

    context("CGVector") {
      it("composes and scales") {
        expect(CGVector(dx: 3, dy: 4) + CGVector(dx: 1, dy: 2)) == CGVector(dx: 4, dy: 6)
        expect(CGVector(dx: 3, dy: 4) - CGVector(dx: 1, dy: 2)) == CGVector(dx: 2, dy: 2)
        expect(CGVector(dx: 3, dy: 4) * 2) == CGVector(dx: 6, dy: 8)
        expect(CGVector(dx: 3, dy: 4) / 2) == CGVector(dx: 1.5, dy: 2)
      }
      it("round-trips through a point") {
        expect(CGPoint(x: 3, y: 4).asVector.asPoint) == CGPoint(x: 3, y: 4)
      }
    } // context("CGVector")

    context("CGRect") {
      it("centers on a point") {
        let sut = CGRect(centeredOn: .zero, size: CGSize(width: 10, height: 20))
        expect(sut.origin) == CGPoint(x: -5, y: -10)
        expect(sut.size) == CGSize(width: 10, height: 20)
        expect(sut.midX) == 0
        expect(sut.midY) == 0
      }
      it("scales origin and size together") {
        let sut = CGRect(x: 1, y: 2, width: 3, height: 4) * 2
        expect(sut) == CGRect(x: 2, y: 4, width: 6, height: 8)
      }
    } // context("CGRect")

    context("clamp") {
      it("constrains to the range") {
        expect(clamp(5, min: 0, max: 10)) == 5
        expect(clamp(-1, min: 0, max: 10)) == 0
        expect(clamp(11, min: 0, max: 10)) == 10
      }
    } // context("clamp")

    context("lerp") {
      it("returns the endpoints at 0 and 1") {
        expect(lerp(10, 20, 0)) == 10
        expect(lerp(10, 20, 1)) == 20
      }
      it("interpolates in between") {
        expect(lerp(10, 20, 0.5)) == 15
        expect(lerp(CGPoint(x: 0, y: 0), CGPoint(x: 10, y: 20), 0.5)) == CGPoint(x: 5, y: 10)
        expect(lerp(CGSize(width: 0, height: 0), CGSize(width: 10, height: 20), 0.5)) == CGSize(width: 5, height: 10)
      }
      it("extrapolates past the endpoints") {
        // Overshoot is meaningful for spring-like motion, so progress is not
        // clamped.
        expect(lerp(0, 10, 1.5)) == 15
        expect(lerp(0, 10, -0.5)) == -5
      }
    } // context("lerp")
  }
}
