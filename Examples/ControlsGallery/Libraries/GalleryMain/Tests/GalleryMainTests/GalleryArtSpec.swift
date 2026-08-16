// Copyright (c) 2026 Modaal.dev
// Licensed under the MIT License. See LICENSE file for details.

@testable import GalleryMain
import Nimble
import Quick
import SpriteKit

/// The art is a resource, and a resource that stops being copied into the
/// bundle produces a page that draws nothing rather than a build failure.
final class GalleryArtSpec: QuickSpec {
  static override func spec() {

    it("ships every texture the pages ask for") {
      for name in GalleryArt.allNames {
        expect(GalleryArt.isPresent(name)).to(beTrue(), description: name)
      }
    }

    it("loads each texture at its authored pixel size") {
      // Also catches the `.process` mistake: re-encoding a PNG through the
      // resource pipeline can change its scale, and every screenshot reference
      // was recorded against these exact files.
      let expected: [String: CGSize] = [
        GalleryArt.tileWood: CGSize(width: 256, height: 256),
        GalleryArt.panel: CGSize(width: 448, height: 222),
        GalleryArt.shadowSoft: CGSize(width: 129, height: 129),
        GalleryArt.progressTrack: CGSize(width: 904, height: 11),
        GalleryArt.progressFill: CGSize(width: 366, height: 14),
        GalleryArt.checkboxOff: CGSize(width: 80, height: 80),
        GalleryArt.checkboxOn: CGSize(width: 80, height: 80),
        GalleryArt.buttonClose: CGSize(width: 55, height: 54),
        // A point larger than the normal state in the source art. `Button`
        // draws every state at the node's own size, so this is recorded rather
        // than corrected.
        GalleryArt.buttonClosePressed: CGSize(width: 56, height: 56),
      ]
      for (name, size) in expected {
        expect(GalleryArt.texture(name).size()).to(equal(size), description: name)
      }
    }

    it("leaves the shadow's centre at one source pixel") {
      // 129 points across with cap insets of 64 leaves a one-pixel centre,
      // which is what keeps the soft shadow a 1 KB file at any drawn size.
      // Resizing the asset turns that stretched pixel into a stretched
      // gradient.
      let side = GalleryArt.texture(GalleryArt.shadowSoft).size().width
      expect(side - 64 * 2) == 1
    }
  }
}
