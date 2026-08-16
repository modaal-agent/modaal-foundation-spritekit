// Copyright (c) 2026 Modaal.dev
// Licensed under the MIT License. See LICENSE file for details.

@testable import ModaalSpriteKitUtils
import Nimble
import Quick
import SpriteKit
import UIKit

final class SKTextureDrawingSpec: QuickSpec {
  static override func spec() {
    context("SKTexture.draw(size:scale:draw:)") {
      it("produces a texture sized in pixels") {
        let sut = SKTexture.draw(size: CGSize(width: 10, height: 20), scale: 2) { bounds, _, context in
          context.setFillColor(UIColor.red.cgColor)
          context.fill(bounds)
        }

        expect(sut).toNot(beNil())
        expect(sut?.size()) == CGSize(width: 20, height: 40)
      }
      it("hands the drawing closure the scaled bounds") {
        var observedBounds = CGRect.zero
        var observedScale: CGFloat = 0
        _ = SKTexture.draw(size: CGSize(width: 10, height: 20), scale: 3) { bounds, scale, _ in
          observedBounds = bounds
          observedScale = scale
        }

        expect(observedBounds) == CGRect(x: 0, y: 0, width: 30, height: 60)
        expect(observedScale) == 3
      }
      it("returns nil for a size that rounds down to no pixels") {
        // A zero-width bitmap context cannot be created. Returning nil lets
        // the caller handle it, where constructing the context anyway logs a
        // CoreGraphics error and yields a texture with nothing in it.
        expect(SKTexture.draw(size: .zero, scale: 2) { _, _, _ in }).to(beNil())
        expect(SKTexture.draw(size: CGSize(width: 10, height: 0), scale: 2) { _, _, _ in }).to(beNil())
      }
      it("does not invoke the drawing closure when the size is empty") {
        var invoked = false
        _ = SKTexture.draw(size: .zero, scale: 2) { _, _, _ in invoked = true }

        expect(invoked) == false
      }
    } // context("SKTexture.draw(size:scale:draw:)")

    context("SKTexture.from(_:size:scale:)") {
      it("resamples an image to the requested point size") {
        let image = Self.makeImage(size: CGSize(width: 4, height: 4))
        let sut = SKTexture.from(image, size: CGSize(width: 10, height: 10), scale: 2)

        expect(sut).toNot(beNil())
        expect(sut?.size()) == CGSize(width: 20, height: 20)
      }
      it("returns nil for an image with no backing bitmap") {
        // Symbol- and CIImage-backed instances have no `cgImage`; the caller
        // gets nil rather than a blank texture that looks like a missing asset.
        expect(SKTexture.from(UIImage(), size: CGSize(width: 10, height: 10), scale: 1)).to(beNil())
      }
    } // context("SKTexture.from(_:size:scale:)")

    context("roundToHairline") {
      it("snaps to whole pixels at the given density") {
        expect(roundToHairline(0.5, displayScale: 2)) == 0.5
        expect(roundToHairline(0.4, displayScale: 2)) == 0.5
        expect(roundToHairline(0.1, displayScale: 2)) == 0
        expect(roundToHairline(1.0 / 3.0, displayScale: 3)) == CGFloat(1) / 3
      }
      it("snaps both components of a size") {
        let sut = roundToHairline(CGSize(width: 0.4, height: 1.1), displayScale: 2)
        expect(sut) == CGSize(width: 0.5, height: 1.0)
      }
      it("passes the value through when there is no density") {
        expect(roundToHairline(0.37, displayScale: 0)) == 0.37
      }
    } // context("roundToHairline")

    context("SKTexture.cropped(to:cornerRadius:)") {
      it("returns nil for an empty crop") {
        let texture = Self.makeTexture(size: CGSize(width: 20, height: 20))
        expect(texture.cropped(to: .zero)).to(beNil())
      }
    } // context("SKTexture.cropped(to:cornerRadius:)")
  }

  // MARK: - Helpers

  private static func makeImage(size: CGSize) -> UIImage {
    UIGraphicsImageRenderer(size: size).image { context in
      UIColor.red.setFill()
      context.fill(CGRect(origin: .zero, size: size))
    }
  }

  private static func makeTexture(size: CGSize) -> SKTexture {
    SKTexture(image: makeImage(size: size))
  }
}
