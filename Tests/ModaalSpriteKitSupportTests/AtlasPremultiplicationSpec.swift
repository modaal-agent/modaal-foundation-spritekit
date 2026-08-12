// Copyright (c) 2026 Modaal.dev
// Licensed under the MIT License. See LICENSE file for details.

@testable import ModaalSpriteKitSupport
import Foundation
import Nimble
import Quick
import SpriteKit

/// The one assumption the atlas pipeline cannot check anywhere else.
///
/// `AtlasPage` hands SpriteKit raw RGBA8 with no colour space and no metadata,
/// and everything upstream is built on a claim about what SpriteKit does with
/// those bytes: that it reads them as **already premultiplied**. That claim is
/// why the packer premultiplies, why the map records `premultiplied`, and why
/// the loader refuses a page whose header does not carry the flag. If it were
/// backwards, all of it would be backwards together — and nothing would fail.
///
/// The rest of the suite is blind to this on purpose: its fixture is built from
/// pixels that are fully opaque or fully transparent, where the two encodings
/// are the same bytes. So the fixture cannot ask the question, and these tests
/// use partial alpha, which is the only thing that can.
///
/// This is a test of a platform behaviour rather than of our own code, which is
/// unusual and deliberate: it is a tripwire. If a future SpriteKit starts
/// premultiplying on our behalf, every sprite in every game built from this
/// template gains a halo, and this is the only place that would say so.
final class AtlasPremultiplicationSpec: QuickSpec {
  static override func spec() {

    /// Saturated and far from grey: the error is proportional to the colour, so
    /// a grey subject would understate it and a white one would hide the hue.
    let colour = (r: 255, g: 40, b: 0)
    let width = 256, height = 8

    /// One image, two encodings. Column `x` has alpha `x`, so every
    /// representable alpha appears — the verdict covers the whole domain rather
    /// than samples of it.
    func ramp(premultiplied: Bool) -> Bitmap {
      var pixels = [UInt8](repeating: 0, count: width * height * 4)
      for x in 0..<width {
        let a = x
        func channel(_ c: Int) -> UInt8 {
          premultiplied ? UInt8((Double(c) * Double(a) / 255).rounded()) : UInt8(c)
        }
        // Straight alpha with the colour cleared under fully-transparent
        // pixels: what a default packer export actually looks like.
        let rgb = (a == 0 && !premultiplied) ? (UInt8(0), UInt8(0), UInt8(0))
          : (channel(colour.r), channel(colour.g), channel(colour.b))
        for y in 0..<height {
          let i = (y * width + x) * 4
          pixels[i] = rgb.0
          pixels[i + 1] = rgb.1
          pixels[i + 2] = rgb.2
          pixels[i + 3] = UInt8(a)
        }
      }
      return Bitmap(width: width, height: height, pixels: pixels)
    }

    /// Draw the bitmap one texel per pixel onto a cleared target.
    ///
    /// A cleared target is the whole point: premultiplied `over` is the
    /// identity against nothing, so the readback is the source exactly as
    /// SpriteKit understood it — with no blend and no backdrop to argue about.
    func readBack(_ bitmap: Bitmap) -> Bitmap? {
      let texture = SKTexture(
        data: Data(bitmap.pixels),
        size: CGSize(width: bitmap.width, height: bitmap.height), flipped: true)
      texture.filteringMode = .nearest
      let node = SKSpriteNode(texture: texture)
      node.size = CGSize(width: bitmap.width, height: bitmap.height)
      return renderOffscreen(node, size: node.size)
    }

    context("the bytes handed to SKTexture(data:size:)") {

      it("are taken at face value — SpriteKit does not premultiply them") {
        // Both encodings come back unchanged. That is the whole finding: the
        // texture is a pass-through, so what the page holds is what gets
        // composited, and premultiplying is the packer's job.
        for premultiplied in [true, false] {
          let source = ramp(premultiplied: premultiplied)
          guard let rendered = readBack(source) else {
            fail("offscreen render failed")
            return
          }
          expect(meanAbsDiff(rendered, source)).to(
            equal(0),
            description: premultiplied
              ? "a premultiplied page must survive the round trip unchanged"
              : "a straight-alpha page must ALSO come back unchanged — if this "
                + "one starts differing, SpriteKit has begun premultiplying and "
                + "the packer must stop")
        }
      }

      it("leave a straight-alpha page holding values premultiplied data cannot hold") {
        // rgb > a is arithmetically impossible after a premultiply, so this is
        // proof rather than inference: SpriteKit did not perform one.
        guard let rendered = readBack(ramp(premultiplied: false)) else {
          fail("offscreen render failed")
          return
        }
        var impossible = 0
        for x in 0..<width {
          let (r, g, b, a) = rendered[x, 0]
          if r > a || g > a || b > a { impossible += 1 }
        }
        // 254 of 256: alpha 0 is cleared and alpha 255 cannot be exceeded.
        expect(impossible).to(
          equal(254),
          description: "a straight-alpha page must come back with rgb > a on every "
            + "partially transparent column")
      }
    } // context("the bytes handed to SKTexture(data:size:)")

    context("what a page that skipped the multiply costs on screen") {

      it("is worst against a dark backdrop, and is a halo rather than a dark fringe") {
        // Composited here rather than in SpriteKit, so the arithmetic being
        // compared against is visible in this file: premultiplied `over` is
        // `src + dst * (1 - a)`.
        func maxErrorOverBackdrop(_ bitmap: Bitmap, _ backdrop: Int) -> (max: Int, signed: Int) {
          guard let rendered = readBack(bitmap) else { return (-1, 0) }
          var worst = 0, worstSigned = 0
          for x in 0..<width {
            let a = x
            // What the artist meant: colour at coverage `a` over the backdrop.
            func truth(_ c: Int) -> Int {
              Int((Double(c) * Double(a) / 255 + Double(backdrop) * (1 - Double(a) / 255))
                .rounded())
            }
            let (r, _, _, _) = rendered[x, 0]
            let got = min(255, Int(r) + Int((Double(backdrop) * (1 - Double(a) / 255)).rounded()))
            let delta = got - truth(colour.r)
            if abs(delta) > worst {
              worst = abs(delta)
              worstSigned = delta
            }
          }
          return (worst, worstSigned)
        }

        let correct = maxErrorOverBackdrop(ramp(premultiplied: true), 0)
        expect(correct.max).to(
          equal(0), description: "the control: a premultiplied page must composite exactly")

        let onBlack = maxErrorOverBackdrop(ramp(premultiplied: false), 0)
        let onWhite = maxErrorOverBackdrop(ramp(premultiplied: false), 255)

        // The direction matters and is the opposite of the folklore: the error
        // is always positive — the sprite's own colour at full strength where
        // it should have faded — so edges read as a bright halo, never as a
        // dark fringe. It is worst where the backdrop is darkest, and clamping
        // hides most of it on white, which is how it survives review.
        expect(onBlack.signed).to(
          beGreaterThan(200),
          description: "against black the edge should be far too bright, not too dark")
        expect(onWhite.max).to(
          beLessThan(onBlack.max),
          description: "a light backdrop hides most of the error — reviewing on "
            + "white is how this ships")
      }
    } // context("what a page that skipped the multiply costs on screen")
  }
}
