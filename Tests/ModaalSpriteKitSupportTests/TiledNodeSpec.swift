// Copyright (c) 2026 Modaal.dev
// Licensed under the MIT License. See LICENSE file for details.

@testable import ModaalSpriteKitSupport
import Nimble
import Quick
import SpriteKit
import simd
import UIKit

/// Two mechanisms, one contract. The shader path and the sprite-grid path have
/// nothing in common internally, so the test that matters most is that they
/// produce the same pixels — the fallback is held to the primary path's output
/// rather than to a separate description of it.
///
/// That contract holds under `.linear` at every scale, and under `.nearest`
/// only at 1:1; see `TiledNode`'s documentation for the measured divergence.
/// The cases below assert the half callers can rely on rather than pinning the
/// half they cannot.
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
        // The shader path draws a frame correctly, but only from an extruded
        // page, with mipmaps off and no trim. An `SKTexture` reports none of
        // those, so the automatic answer stays the path that needs none of
        // them; `.shader` is opt-in per call site.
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

      it("renders the same fill at every scale under linear filtering") {
        // `.nearest` agrees only at 1:1, which the case above covers. Under
        // `.linear` — the `SKTexture` default, and what a painted or
        // photographic tile ships with — the two paths measured bit-identical
        // minified and magnified as well, so this is where the contract is
        // asserted away from 1:1.
        let size = CGSize(width: 64, height: 48)
        for tileSize in [
          CGSize(width: 5, height: 5), CGSize(width: 16, height: 16),
          CGSize(width: 64, height: 64),
        ] {
          let texture = makeQuadrantTexture(size: tile)
          texture.filteringMode = .linear
          guard
            let shaded = renderOffscreen(
              makeSUT(
                size: size, tileSize: tileSize, mode: .shader,
                texture: texture),
              size: size),
            let gridded = renderOffscreen(
              makeSUT(
                size: size, tileSize: tileSize, mode: .spriteGrid,
                texture: texture),
              size: size)
          else {
            fail("offscreen render failed at tile \(tileSize)")
            return
          }
          expect(meanAbsDiff(shaded, gridded)).to(
            beLessThan(1), description: "tile \(Int(tileSize.width))")
        }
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

    context("tiling an atlas frame under the shader") {
      let fill = CGSize(width: 64, height: 48)

      /// The same tile drawn standalone, which is the output the frame paths
      /// have to reproduce.
      func renderStandalone(tile: CGSize) -> Bitmap? {
        renderOffscreen(
          TiledNode(
            texture: makeQuadrantTexture(), size: fill, tileSize: tile,
            tilingMode: .shader),
          size: fill)
      }

      func renderFrame(
        tile: CGSize,
        extrude: CGFloat,
        mode: TiledNode.TilingMode = .shader,
        turned: Bool = false) -> Bitmap? {
          let texture = makeAtlasFrame(
            of: makeQuadrantTexture(), extrude: extrude, rotatedClockwise: turned)
          return renderOffscreen(
            TiledNode(
              texture: texture, size: fill, tileSize: tile, tilingMode: mode,
              frameOrientation: turned ? .rotatedClockwise : .upright),
            size: fill)
        }

      it("reproduces the standalone fill from an extruded page") {
        // Measured bit-identical — a max channel difference of 0 — at 1:1, at
        // 3.2x minified and at 4x magnified. The tolerance below is for other
        // GPUs, not for a known discrepancy on this one.
        for tile in [
          CGSize(width: 16, height: 16), CGSize(width: 5, height: 5),
          CGSize(width: 64, height: 64),
        ] {
          guard let base = renderStandalone(tile: tile),
            let framed = renderFrame(tile: tile, extrude: 1)
          else {
            fail("offscreen render failed at tile \(tile)")
            return
          }
          expect(meanAbsDiff(base, framed)).to(
            beLessThan(1), description: "tile \(Int(tile.width))")
        }
      }

      it("needs the page's extrusion once the tile is magnified") {
        // The limitation the type documents, pinned as a measurement. Wrapping
        // lands a sample within half a texel of the frame's edge only when the
        // tile is drawn larger than its texels; the filter then mixes in
        // whatever the packer put outside the frame. Max channel error against
        // the standalone render was 0 at 1:1, 79 at 1.5x and 155 at 4x.
        let tile = CGSize(width: 64, height: 64)
        guard let base = renderStandalone(tile: tile),
          let bare = renderFrame(tile: tile, extrude: 0),
          let extruded = renderFrame(tile: tile, extrude: 1)
        else {
          fail("offscreen render failed")
          return
        }
        expect(meanAbsDiff(base, bare)).to(
          beGreaterThan(1), description: "an unextruded page must show the bleed")
        expect(meanAbsDiff(base, extruded)).to(
          beLessThan(1), description: "1 px of extrusion must remove it")
      }

      it("does not bleed at 1:1 or minified, extruded or not") {
        // Stated so the requirement above is not read as "always broken": at
        // 1:1 the samples land on texel centres, and minified they land
        // further inside the frame still. Neither reaches the edge.
        for tile in [CGSize(width: 16, height: 16), CGSize(width: 5, height: 5)] {
          guard let base = renderStandalone(tile: tile),
            let bare = renderFrame(tile: tile, extrude: 0)
          else {
            fail("offscreen render failed at tile \(tile)")
            return
          }
          expect(meanAbsDiff(base, bare)).to(
            beLessThan(1), description: "tile \(Int(tile.width))")
        }
      }

      it("turns a rotated frame back, on both paths") {
        // The packer stores the artwork turned clockwise; both paths turn it
        // back, so a rotated frame draws the same fill as an upright one.
        let tile = CGSize(width: 16, height: 16)
        guard let base = renderStandalone(tile: tile),
          let shaded = renderFrame(tile: tile, extrude: 1, turned: true),
          let gridded = renderFrame(
            tile: tile, extrude: 1, mode: .spriteGrid, turned: true)
        else {
          fail("offscreen render failed")
          return
        }
        expect(meanAbsDiff(base, shaded)).to(beLessThan(1), description: "shader")
        expect(meanAbsDiff(base, gridded)).to(beLessThan(1), description: "grid")
      }

      it("defaults a rotated frame's tile to the upright artwork's size") {
        // The frame's rect is the transposed box, so `size()` reports the
        // artwork's height as its width. Laying out against that would tile a
        // non-square sprite at the wrong pitch on both axes.
        let turned = makeAtlasFrame(
          of: makeQuadrantTexture(size: CGSize(width: 8, height: 16)),
          extrude: 1, rotatedClockwise: true)
        expect(turned.size()) == CGSize(width: 16, height: 8)

        let sut = TiledNode(
          texture: turned, size: CGSize(width: 64, height: 64), tilingMode: .shader,
          frameOrientation: .rotatedClockwise)
        expect(sut.tileSize) == CGSize(width: 8, height: 16)
      }

      it("publishes the frame's rect to the shader") {
        let frame = makeAtlasFrame(of: makeQuadrantTexture(), extrude: 1)
        let sut = TiledNode(
          texture: frame, size: CGSize(width: 64, height: 64), tilingMode: .shader)
        let rect = frame.textureRect()
        let uniform = sut.frameRectUniform.vectorFloat4Value
        expect(CGFloat(uniform.x)).to(beCloseTo(rect.minX))
        expect(CGFloat(uniform.y)).to(beCloseTo(rect.minY))
        expect(CGFloat(uniform.z)).to(beCloseTo(rect.width))
        expect(CGFloat(uniform.w)).to(beCloseTo(rect.height))
      }
    } // context("tiling an atlas frame under the shader")
  }
}
