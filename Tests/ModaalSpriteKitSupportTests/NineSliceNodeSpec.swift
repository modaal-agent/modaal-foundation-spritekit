// Copyright (c) 2026 Modaal.dev
// Licensed under the MIT License. See LICENSE file for details.

@testable import ModaalSpriteKitSupport
import Nimble
import Quick
import SpriteKit
import UIKit

/// The slice map is the whole of this node, and a wrong one still produces
/// nine plausible rectangles. So the load-bearing test is a rendered one: the
/// fixture's cells are uniquely coloured, and each sampled pixel names the
/// source cell that reached it.
final class NineSliceNodeSpec: QuickSpec {
  static override func spec() {

    // Asymmetric on both axes on purpose. Equal insets pass with the y-flip
    // backwards, with the axes transposed, and with the rows reversed.
    let insets = UIEdgeInsets(top: 12, left: 8, bottom: 4, right: 16)
    let textureSize = CGSize(width: 40, height: 40)

    func makeSUT(
      size: CGSize = CGSize(width: 200, height: 100),
      capInsets: UIEdgeInsets? = nil,
      texture: SKTexture? = nil) -> NineSliceNode {
        let caps = capInsets ?? insets
        return NineSliceNode(
          texture: texture
            ?? makeSliceFixtureTexture(size: textureSize, capInsets: caps),
          capInsets: caps,
          size: size)
      }

    /// Sample the centre of each destination band and demand the fixture's
    /// colour for that band.
    ///
    /// Destination geometry for a 200×100 node, from the insets above:
    /// columns 8 / 176 / 16 wide, rows 12 / 84 / 4 tall measured from the top.
    func expectFixtureLayout(_ node: NineSliceNode, line: UInt = #line) {
      let size = CGSize(width: 200, height: 100)
      guard let rendered = renderOffscreen(node, size: size) else {
        fail("offscreen render failed", line: line)
        return
      }
      let columns = [4, 100, 192]
      let rows = [6, 50, 98]
      let names = [["top-left", "top", "top-right"],
                   ["left", "centre", "right"],
                   ["bottom-left", "bottom", "bottom-right"]]

      for (rowIndex, y) in rows.enumerated() {
        for (columnIndex, x) in columns.enumerated() {
          expectPixel(
            rendered, atX: x, y: y,
            toBe: sliceFixtureColors[rowIndex][columnIndex],
            describedAs: "the \(names[rowIndex][columnIndex]) slice",
            line: line)
        }
      }
    }

    context("slice geometry") {
      it("puts every source cell in the destination band of the same name") {
        // The y-flip lives here. `UIEdgeInsets.top` names the visual top,
        // while an `SKTexture` unit rect counts from the bottom, so a slice
        // map that forgets the flip renders the panel's top cap along its
        // bottom edge — which looks deliberate on any symmetric artwork.
        expectFixtureLayout(makeSUT())
      }

      it("stretches only the middle bands when the node grows") {
        // The corners keep their authored size at any node size; the edges and
        // the centre absorb the whole difference. Asserted on the slice sizes
        // rather than on rendered pixels because a stretched band's first
        // points are a linear blend of its edge texel and the corner's — the
        // colours only separate well inside the band, which is a weaker place
        // to measure a boundary.
        let sut = makeSUT(size: CGSize(width: 400, height: 300))
        let slices = sut.children.compactMap { $0 as? SKSpriteNode }

        // Built row-major, visual top-down: 0 is the top-left corner, 4 the
        // centre, 8 the bottom-right corner.
        expect(slices[0].size) == CGSize(width: 8, height: 12)
        expect(slices[4].size) == CGSize(width: 376, height: 284)
        expect(slices[8].size) == CGSize(width: 16, height: 4)

        guard let rendered = renderOffscreen(sut, size: CGSize(width: 400, height: 300))
        else {
          fail("offscreen render failed")
          return
        }
        expectPixel(
          rendered, atX: 4, y: 6, toBe: sliceFixtureColors[0][0],
          describedAs: "the top-left corner, still unstretched")
        expectPixel(
          rendered, atX: 200, y: 150, toBe: sliceFixtureColors[1][1],
          describedAs: "the centre, filling everything between the caps")
      }
    } // context("slice geometry")

    context("cap insets that degenerate") {
      it("drops the slices an inset of zero would leave empty") {
        // 9 / 6 / 3 / 1: the three-slice case is the one that matters in
        // practice — a horizontally stretchable strip — and it must be the
        // same node with different insets, not a second type.
        expect(makeSUT().children.count) == 9
        expect(
          makeSUT(capInsets: UIEdgeInsets(top: 0, left: 8, bottom: 4, right: 16))
            .children.count) == 6
        expect(
          makeSUT(capInsets: UIEdgeInsets(top: 0, left: 8, bottom: 0, right: 16))
            .children.count) == 3
        expect(makeSUT(capInsets: .zero).children.count) == 1
      }

      it("degenerates to a plain stretched sprite at zero insets") {
        let sut = makeSUT(capInsets: .zero, texture: makeFlatTexture())
        let sprite = sut.children.first as? SKSpriteNode

        expect(sprite?.size) == CGSize(width: 200, height: 100)
        expect(sprite?.position) == .zero
      }
    } // context("cap insets that degenerate")

    context("minimum size") {
      it("is the inset sums") {
        expect(makeSUT().minimumSize) == CGSize(width: 24, height: 16)
      }

      it("clamps a size that would overlap the corners") {
        let sut = makeSUT()
        sut.size = CGSize(width: 4, height: 2)

        expect(sut.size) == CGSize(width: 24, height: 16)
      }
    } // context("minimum size")

    context("resizing") {
      it("re-lays the existing slices rather than rebuilding them") {
        // A layout pass that runs twice is what every rotation does; rebuilding
        // would drop and re-add nine nodes each time.
        let sut = makeSUT()
        let before = sut.children

        sut.size = CGSize(width: 300, height: 150)

        expect(sut.children.count) == 9
        expect(sut.children.map(ObjectIdentifier.init))
          == before.map(ObjectIdentifier.init)
      }

      it("ignores a set that changes nothing") {
        let sut = makeSUT()
        let positions = sut.children.map(\.position)

        sut.size = CGSize(width: 200, height: 100)

        expect(sut.children.map(\.position)) == positions
      }
    } // context("resizing")

    context("an atlas frame as the source") {
      it("slices inside the frame, not across the page") {
        // `SKTexture(rect:in:)` resolves its rect against the *page*, not
        // against the frame it is handed — it does not nest. The slice rects
        // are therefore mapped through the frame's own `textureRect()` before
        // being asked for; without that step every sample below comes back as
        // the packer's filler.
        let frame = makeAtlasFrame(
          of: makeSliceFixtureTexture(size: textureSize, capInsets: insets))
        expectFixtureLayout(makeSUT(texture: frame))
      }
    } // context("an atlas frame as the source")
  }
}
