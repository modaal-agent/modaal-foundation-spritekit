// Copyright (c) 2026 Modaal.dev
// Licensed under the MIT License. See LICENSE file for details.

@testable import ModaalSpriteKitSupport
import Foundation
import Nimble
import Quick
import SpriteKit

/// The assertions that catch the errors nothing else catches.
///
/// A rotated sprite read the wrong way, a page loaded upside down, a trim
/// offset mirrored: none of these fail a structural check, throw, or warn. The
/// map stays valid and the game just looks wrong. So each of these tests draws
/// what the loader vends and compares it, pixel for pixel, to the artist's
/// original file.
///
/// The **control** is the first test and it is not a formality. If a flat,
/// unrotated, untrimmed sprite does not reproduce its source exactly, then the
/// page loading or the y-flip is wrong and every other number here is noise.
final class AtlasRenderFidelitySpec: QuickSpec {
  static override func spec() {

    var atlas: LoadedAtlas!

    /// Load the fixture, or a copy of it whose pages are stored in `form`.
    func load(_ form: PageForm? = nil) throws {
      let copy = try form.map {
        try AtlasFixture.bundleDescriptor(at: AtlasFixture.copiedAtlas(form: $0))
      }
      atlas = try TextureAtlasLoader().loadAtlas(copy ?? AtlasFixture.descriptor())
    }

    beforeEach { try load() }

    /// Render the sprite at its authored size and compare it with the source.
    ///
    /// The logical size is the *authored* size, so a trimmed sprite renders
    /// larger than its packed content and reproduces the original file,
    /// transparent margin included. An anchoring error then shows up as a
    /// shifted image rather than a cropped one.
    func rendered(
      _ name: String, sourceFile: String? = nil, line: UInt = #line) -> RenderComparison? {
      guard let node = atlas.spriteNode(for: name) else {
        fail("no sprite named '\(name)'", line: line)
        return nil
      }
      guard let source = AtlasFixture.sourceBitmap(sourceFile ?? name) else {
        fail("no source artwork for '\(sourceFile ?? name)'", line: line)
        return nil
      }

      expect(node.logicalSize).to(
        equal(CGSize(width: source.width, height: source.height)),
        description: "logical size must be the authored size")
      return compare(node, size: node.logicalSize, to: source)
    }

    /// Demand that the sprite renders as its source does, to the byte.
    func expectRendersLikeSource(
      _ name: String, sourceFile: String? = nil, line: UInt = #line) {
      guard let result = rendered(name, sourceFile: sourceFile, line: line) else { return }
      expect(result.direct).to(
        equal(0),
        description: "'\(name)' must render byte-identical to its source — \(result)")
    }

    context("a flat sprite — the control") {
      it("renders byte-identical to the artwork") {
        // If this fails, nothing below it means anything: either the page came
        // in upside down, or the sub-rect y-flip is wrong.
        expectRendersLikeSource("flat")
      }
    } // context("a flat sprite — the control")

    context("a rotated sprite") {
      it("renders byte-identical to the artwork") {
        // The wrong rotation direction is not obvious by eye — on a
        // near-uniform sprite the two differ by only a few units out of 255 —
        // which is exactly why this is a pixel comparison.
        expectRendersLikeSource("spun")
      }
    } // context("a rotated sprite")

    context("a trimmed sprite") {
      it("renders byte-identical to the artwork, margin included") {
        // The margin the packer dropped has to come back, in the right place.
        expectRendersLikeSource("padded")
      }
    } // context("a trimmed sprite")

    context("a sprite that is both rotated and trimmed") {
      it("renders byte-identical to the artwork") {
        // Rotation and trim compose, and getting the order or the axis wrong
        // still produces a sprite that looks plausible on its own.
        expectRendersLikeSource("spun_padded")
      }
    } // context("a sprite that is both rotated and trimmed")

    context("an aliased sprite") {
      it("renders the artwork it shares a rect with") {
        // Auto-aliasing is on by default in the recommended packer and
        // collapses duplicate sprites onto one rect under several names.
        expectRendersLikeSource("flat_alias", sourceFile: "flat")
      }
    } // context("an aliased sprite")

    context("a sprite on the second page") {
      it("renders byte-identical to the artwork") {
        // Multipage is not decoration: a packer splits an atlas that outgrows
        // one page, and a loader that read only page 1 would lose the rest
        // without saying so.
        expectRendersLikeSource("second_page")
      }
    } // context("a sprite on the second page")

    context("an atlas in another form") {
      let sprites = ["flat", "spun", "padded", "spun_padded", "second_page"]

      it("renders byte-identical to the artwork from packed pages") {
        try load(.lzfse)
        for name in sprites { expectRendersLikeSource(name) }
      }

      it("renders close to the artwork from ASTC blocks, and the right way up") {
        // Blocks keep what their pixels have in common, so a picture comes back
        // close to what it was. The fixture's steep ramps are hard for them; the
        // turned and flipped sprites are still far from the source.
        for form in [PageForm.astc, .plainASTC] {
          try load(form)
          for name in sprites {
            guard let result = rendered(name) else { continue }
            expect(result.direct).to(beLessThan(6), description: "'\(name)' — \(result)")
            expect(result.flipped).to(
              beGreaterThan(3 * (result.direct ?? 255)), description: "'\(name)' — \(result)")
          }
        }
      }
    } // context("an atlas in another form")
  }
}
