// Copyright (c) 2026 Modaal.dev
// Licensed under the MIT License. See LICENSE file for details.

@testable import ModaalSpriteKitSupport
import Nimble
import Quick
import SpriteKit
import UIKit

/// Two mechanisms, one contract. The shader path and the sprite-grid path have
/// nothing in common internally, so the test that matters most is that they
/// produce the same pixels — the fallback is held to the primary path's output
/// rather than to a separate description of it.
final class TiledNodeSpec: QuickSpec {
  static override func spec() {

    let tile = CGSize(width: 16, height: 16)

    func makeSUT(
      size: CGSize = CGSize(width: 64, height: 64),
      tileSize: CGSize? = nil,
      mode: TiledNode.TilingMode = .automatic,
      texture: SKTexture? = nil) -> TiledNode {
        TiledNode(
          texture: texture ?? makeQuadrantTexture(size: tile),
          size: size,
          tileSize: tileSize,
          tilingMode: mode)
      }

    context("mode resolution") {
      it("gives a standalone texture the shader") {
        // One node, one draw, and a resize that is a uniform write — the right
        // default for a full-screen background.
        expect(makeSUT().resolvedMode) == .shader
      }

      it("gives an atlas frame the sprite grid") {
        // Under the shader a frame's texture coordinates span its sub-rect of
        // the page, so wrapping them samples whatever was packed alongside.
        let frame = makeAtlasFrame(of: makeQuadrantTexture(size: tile))
        expect(makeSUT(texture: frame).resolvedMode) == .spriteGrid
      }

      it("honours an explicitly requested mode") {
        expect(makeSUT(mode: .spriteGrid).resolvedMode) == .spriteGrid

        let frame = makeAtlasFrame(of: makeQuadrantTexture(size: tile))
        expect(makeSUT(mode: .shader, texture: frame).resolvedMode) == .shader
      }

      it("defaults the tile size to the texture's own size") {
        let sut = makeSUT(mode: .spriteGrid)
        expect(sut.tileSize) == tile
        expect(sut.tiles.count) == 16  // 64/16 squared
      }
    } // context("mode resolution")

    context("the two paths agree") {
      it("renders the same fill from the same standalone texture") {
        // `.nearest` on both, so the comparison is of geometry rather than of
        // two filtering implementations.
        let texture = makeQuadrantTexture(size: tile)
        texture.filteringMode = .nearest
        let size = CGSize(width: 64, height: 48)

        guard
          let shaded = renderOffscreen(
            makeSUT(size: size, mode: .shader, texture: texture), size: size),
          let gridded = renderOffscreen(
            makeSUT(size: size, mode: .spriteGrid, texture: texture), size: size)
        else {
          fail("offscreen render failed")
          return
        }

        expect(meanAbsDiff(shaded, gridded)).to(
          beLessThan(1),
          description: "the fallback must reproduce the shader's output")
      }
    } // context("the two paths agree")

    context("the fill repeats") {
      it("is periodic at the tile size, on both paths") {
        // What "tiling" means, stated as an assertion: the pixel one tile to
        // the right and the pixel one tile down are the same pixel. A fill
        // that stretched the texture instead would pass no part of this.
        for mode in [TiledNode.TilingMode.shader, .spriteGrid] {
          let texture = makeQuadrantTexture(size: tile)
          texture.filteringMode = .nearest
          let size = CGSize(width: 32, height: 32)
          guard
            let rendered = renderOffscreen(
              makeSUT(size: size, mode: mode, texture: texture), size: size)
          else {
            fail("offscreen render failed for \(mode)")
            return
          }

          // Sampled two points in from each tile boundary: the boundary pixels
          // themselves are where a rasterizer is allowed to disagree with
          // itself, and the seam is not what this test is about.
          for y in stride(from: 2, to: 14, by: 4) {
            for x in stride(from: 2, to: 14, by: 4) {
              let origin = rendered[x, y]
              expect(rendered[x + 16, y] == origin).to(
                beTrue(), description: "\(mode): horizontal repeat at (\(x), \(y))")
              expect(rendered[x, y + 16] == origin).to(
                beTrue(), description: "\(mode): vertical repeat at (\(x), \(y))")
            }
          }
        }
      }

      it("draws the texture the right way up") {
        // The quadrant fixture is asymmetric on both axes, so a y-flip in
        // either path shows up as the wrong colour in the first tile. Red is
        // the fixture's top-left.
        let texture = makeQuadrantTexture(size: tile)
        texture.filteringMode = .nearest
        let size = CGSize(width: 32, height: 32)

        for mode in [TiledNode.TilingMode.shader, .spriteGrid] {
          guard
            let rendered = renderOffscreen(
              makeSUT(size: size, mode: mode, texture: texture), size: size)
          else {
            fail("offscreen render failed for \(mode)")
            return
          }
          expectPixel(
            rendered, atX: 2, y: 2, toBe: .rgb(255, 0, 0),
            describedAs: "\(mode): the tile's top-left quadrant")
          expectPixel(
            rendered, atX: 2, y: 14, toBe: .rgb(0, 0, 255),
            describedAs: "\(mode): the tile's bottom-left quadrant")
        }
      }
    } // context("the fill repeats")

    context("resizing, sprite grid") {
      it("adds only the tiles the new size needs") {
        let sut = makeSUT(mode: .spriteGrid)
        expect(sut.tiles.count) == 16

        sut.size = CGSize(width: 96, height: 64)
        expect(sut.tiles.count) == 24

        sut.size = CGSize(width: 64, height: 64)
        expect(sut.tiles.count) == 16
      }

      it("keeps the tile phase anchored at the node's origin") {
        // Tiles sit at absolute multiples of the tile size from the origin, so
        // a background that re-lays on rotation grows at its edges instead of
        // sliding. Anchoring the grid at the fill's own corner would move
        // every tile on every resize.
        let sut = makeSUT(mode: .spriteGrid)
        expect(sut.tiles.map(\.position)).to(contain(CGPoint(x: 0, y: 0)))
        expect(sut.tiles.map(\.position)).to(contain(CGPoint(x: -16, y: -16)))

        sut.size = CGSize(width: 160, height: 96)

        expect(sut.tiles.map(\.position)).to(contain(CGPoint(x: 0, y: 0)))
        expect(sut.tiles.map(\.position)).to(contain(CGPoint(x: -16, y: -16)))
      }

      it("re-tiles when the tile size changes") {
        let sut = makeSUT(mode: .spriteGrid)

        sut.tileSize = CGSize(width: 32, height: 32)

        expect(sut.tileSize) == CGSize(width: 32, height: 32)
        expect(sut.tiles.count) == 4
        expect(sut.tiles.first?.size) == CGSize(width: 32, height: 32)
      }
    } // context("resizing, sprite grid")

    context("resizing, shader") {
      it("is a uniform update, with no nodes added or removed") {
        let sut = makeSUT(mode: .shader)
        expect(sut.tiles).to(beEmpty())
        expect(sut.tileCountUniform.vectorFloat2Value.x) == 4  // 64 / 16

        sut.size = CGSize(width: 160, height: 64)

        expect(sut.tiles).to(beEmpty())
        expect(sut.tileCountUniform.vectorFloat2Value.x) == 10
      }

      it("moves the phase with the fill, so tile boundaries stay put") {
        // The phase is the fill's lower-left corner measured in tiles. Holding
        // it at zero instead would anchor the pattern to the corner and slide
        // the whole fill on every resize.
        let sut = makeSUT(mode: .shader)
        expect(sut.tilePhaseUniform.vectorFloat2Value.x) == -2  // -32 / 16

        sut.size = CGSize(width: 160, height: 64)

        expect(sut.tilePhaseUniform.vectorFloat2Value.x) == -5
      }
    } // context("resizing, shader")
  }
}
