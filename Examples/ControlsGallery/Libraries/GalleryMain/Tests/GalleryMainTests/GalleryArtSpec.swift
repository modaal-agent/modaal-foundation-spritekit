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

    it("loads the packed atlas out of the target's bundle") {
      // `TextureAtlasLoader` throws for a missing, malformed or
      // wrongly-encoded atlas, and `GalleryArt` swallows that into a `nil` so
      // the app still lays out. This is where the swallowed error fails.
      expect(GalleryArt.atlas).notTo(beNil())
    }

    it("holds every sprite the generated enum names") {
      // `GallerySprite` is written by the packer from the artwork, so a case
      // the atlas does not have means the enum and the page were regenerated
      // from different runs.
      let names = GalleryArt.atlas?.textureNames ?? []
      for sprite in GallerySprite.allCases {
        expect(names.contains(sprite.rawValue)).to(
          beTrue(), description: sprite.rawValue)
      }
    }

    it("vends every sprite as a texture rather than a node") {
      // `atlaspack pack` writes untrimmed, unrotated frames. `texture(named:)`
      // returns `nil` for either, so this fails if the atlas is ever repacked
      // by a tool that trims or rotates — which needs `spriteNode(for:)` at
      // every call site, not a change here.
      for sprite in GallerySprite.allCases {
        expect(GalleryArt.atlas?.texture(named: sprite)).notTo(
          beNil(), description: sprite.rawValue)
      }
    }

    it("loads each texture at its authored pixel size") {
      // The atlas frames carry the authored size, so this catches a repack
      // that resampled the artwork. For `tileWood` it also catches the
      // `.process` mistake: re-encoding a PNG through the resource pipeline
      // can change its scale, and every screenshot reference was recorded
      // against that exact file.
      let expected: [GallerySprite: CGSize] = [
        .panel: CGSize(width: 448, height: 222),
        .shadowSoft: CGSize(width: 129, height: 129),
        .progressTrack: CGSize(width: 904, height: 11),
        .progressFill: CGSize(width: 366, height: 14),
        .checkboxOff: CGSize(width: 80, height: 80),
        .checkboxOn: CGSize(width: 80, height: 80),
        .buttonClose: CGSize(width: 55, height: 54),
        // A point larger than the normal state in the source art. `Button`
        // draws every state at the node's own size, so this is recorded rather
        // than corrected.
        .buttonClosePressed: CGSize(width: 56, height: 56),
      ]
      for (sprite, size) in expected {
        expect(GalleryArt.texture(sprite).size()).to(
          equal(size), description: sprite.rawValue)
      }
      expect(GalleryArt.tileWood.size()) == CGSize(width: 256, height: 256)
    }

    it("keeps the tile a standalone texture") {
      // `TiledNode` picks the shader path only for a texture whose unit rect
      // is the whole image, and the Tiled backgrounds screen forces that path
      // to compare it against the sprite grid. Packing this tile into the
      // atlas would leave the comparison drawing the atlas's other sprites.
      expect(GalleryArt.tileWood.textureRect())
        == CGRect(x: 0, y: 0, width: 1, height: 1)
      expect(GalleryArt.atlas?.textureNames.contains("tile-wood")).to(beFalse())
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
