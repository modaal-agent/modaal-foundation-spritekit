// Copyright (c) 2026 Modaal.dev
// Licensed under the MIT License. See LICENSE file for details.

@testable import ModaalSpriteKitSupport
import Nimble
import Quick
import SpriteKit
import UIKit

final class TextureFilledLabelNodeSpec: QuickSpec {
  static override func spec() {
    let font = UIFont.systemFont(ofSize: 32, weight: .bold)
    let fillTexture = makeQuadrantTexture(size: CGSize(width: 64, height: 64))

    func makeSUT(text: String = "Level 1") -> TextureFilledLabelNode {
      TextureFilledLabelNode(text: text, font: font, fillTexture: fillTexture)
    }

    let padding = TextureFilledLabelNode.fillPadding

    context("composition") {
      it("cuts the fill with the text") {
        let sut = makeSUT()
        let crop = sut.children.compactMap { $0 as? SKCropNode }.first

        expect(crop).toNot(beNil())
        expect(crop?.maskNode) === sut.label
        expect(sut.fill.parent) === crop
      }
      it("draws the mask in the font it was given") {
        // Via `ThemedLabel`, so a resolved `UIFont` renders as itself here,
        // without `SKLabelNode`'s PostScript-name fallback to Times New Roman.
        let sut = makeSUT(text: "Level 1")
        let attributes = sut.label.attributedText?.attributes(at: 0, effectiveRange: nil)

        expect(sut.label.attributedText?.string) == "Level 1"
        expect((attributes?[.font] as? UIFont)?.familyName) == font.familyName
      }
    } // context("composition")

    context("the fill's size") {
      it("covers the text's bounds, grown by the padding") {
        let sut = makeSUT()
        let bounds = sut.label.calculateAccumulatedFrame()

        expect(sut.fill.size.width).to(beCloseTo(bounds.width + padding * 2, within: 0.001))
        expect(sut.fill.size.height).to(beCloseTo(bounds.height + padding * 2, within: 0.001))
      }
      it("is centred on the text, not on the node's origin") {
        // An `SKLabelNode`'s frame is not symmetric about its origin — cap
        // height and descenders differ — so a fill placed at `.zero` would
        // leave the bottom of the glyphs unpainted.
        let sut = makeSUT()
        let bounds = sut.label.calculateAccumulatedFrame()

        expect(sut.fill.position.x).to(beCloseTo(bounds.midX, within: 0.001))
        expect(sut.fill.position.y).to(beCloseTo(bounds.midY, within: 0.001))
      }
      it("reports the fill's rect as the node's own frame") {
        let sut = makeSUT()
        let frame = sut.calculateAccumulatedFrame()
        let bounds = sut.label.calculateAccumulatedFrame()

        expect(frame.width).to(beCloseTo(bounds.width + padding * 2, within: 0.001))
      }
    } // context("the fill's size")

    context("changing the text") {
      it("re-sizes the fill") {
        let sut = makeSUT(text: "1")
        let narrow = sut.fill.size.width

        sut.text = "Level 100"

        expect(sut.text) == "Level 100"
        expect(sut.fill.size.width) > narrow
      }
      it("keeps the same fill and mask objects") {
        // A page that updates a score every frame must not be rebuilding two
        // nodes and re-parenting them each time.
        let sut = makeSUT(text: "1")
        let fill = sut.fill
        let label = sut.label

        sut.text = "2"

        expect(sut.fill) === fill
        expect(sut.label) === label
      }
      it("does nothing when set to the text it already shows") {
        let sut = makeSUT(text: "Level 1")
        let size = sut.fill.size

        sut.text = "Level 1"

        expect(sut.fill.size) == size
      }
    } // context("changing the text")

    context("an empty string") {
      it("draws nothing, and needs no special case to do it") {
        // `SKLabelNode` reports a degenerate 2x2 frame for a label with no
        // glyphs rather than a zero one, so there is no zero-sized sprite to
        // guard against — and the mask has no coverage, so the crop passes
        // nothing through. An empty *mask node* is not the `maskNode = nil`
        // case, which disables cropping and would draw the fill in full.
        let scene = SKScene(size: CGSize(width: 40, height: 40))
        scene.backgroundColor = .black
        scene.anchorPoint = CGPoint(x: 0.5, y: 0.5)
        scene.addChild(makeSUT(text: ""))

        guard let bitmap = renderOffscreen(scene, size: CGSize(width: 40, height: 40))
        else {
          fail("offscreen render failed")
          return
        }
        expectPixel(
          bitmap, atX: 20, y: 20, toBe: .clear,
          describedAs: "an empty label's fill")
      }
      it("comes back when the text does") {
        let sut = makeSUT(text: "")
        let empty = sut.fill.size.width

        sut.text = "Ready"

        expect(sut.fill.size.width) > empty
      }
    } // context("an empty string")

    context("accessibility") {
      it("stays out of the tree, being decoration") {
        expect(makeSUT().isAccessibilityElement) == false
      }
      it("defaults its label to the text") {
        // So a caller using one as a heading opts in with one line and does not
        // repeat the string it already passed.
        let sut = makeSUT(text: "Chapter One")
        expect(sut.accessibilityLabel) == "Chapter One"
      }
      it("lets the caller say something else") {
        let sut = makeSUT(text: "1/3")
        sut.accessibilityLabel = "Chapter one of three"
        expect(sut.accessibilityLabel) == "Chapter one of three"

        sut.accessibilityLabel = nil
        expect(sut.accessibilityLabel) == "1/3"
      }
    } // context("accessibility")
  }
}
