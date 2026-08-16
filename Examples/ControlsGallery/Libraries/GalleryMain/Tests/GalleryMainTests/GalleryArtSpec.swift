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

    it("gives the button's two primary states different pictures") {
      // The pressed texture is only ever seen while a finger is down, so
      // nothing else would notice the two entries pointing at one frame.
      expect(GalleryArt.texture(GalleryArt.buttonPrimary))
        !== GalleryArt.texture(GalleryArt.buttonPrimaryPressed)
      expect(GalleryArt.texture(GalleryArt.buttonPrimary))
        !== GalleryArt.texture(GalleryArt.buttonDisabled)
    }

    it("loads each texture at its authored pixel size") {
      // The atlas frames carry the authored size, so this catches a repack
      // that resampled the artwork.
      //
      // Compared per axis with a tolerance rather than as an equal `CGSize`:
      // `SKTexture.size()` multiplies the frame's unit rect back out by the
      // page dimensions, so a frame that divides the page unevenly comes back
      // a fraction of a point off. Adding a sprite changes the page width and
      // moves which frames land exactly — the artwork has not been resampled.
      let expected: [GallerySprite: CGSize] = [
        .tileWood: CGSize(width: 256, height: 256),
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
        .buttonPrimary: CGSize(width: 96, height: 88),
        .buttonPrimaryPressed: CGSize(width: 96, height: 88),
        .buttonDisabled: CGSize(width: 112, height: 112),
        // The Slider & Progress page draws the rope at this exact height, so
        // a resample here would squash the rings at its ends into ovals: the
        // cap insets hold their width, and nothing holds their height.
        .sliderTrack: CGSize(width: 696, height: 52),
        .sliderThumb: CGSize(width: 44, height: 44),
      ]
      for (sprite, size) in expected {
        let actual = GalleryArt.texture(sprite).size()
        expect(actual.width).to(
          beCloseTo(size.width, within: 0.01), description: sprite.rawValue)
        expect(actual.height).to(
          beCloseTo(size.height, within: 0.01), description: sprite.rawValue)
      }
    }

    it("packs the tile inside the page, which is what the shader path needs") {
      // The Tiled backgrounds screen forces `TiledNode`'s shader path, which
      // draws a frame correctly only from a page that extrudes. `atlaspack`
      // writes 1 px of extrusion and 2 px of padding, so the tile's rect sits
      // strictly inside the page instead of touching an edge — the property
      // `--extrude 0` would remove, and the one that keeps a magnified tile
      // from filtering in its neighbours.
      let rect = GalleryArt.texture(.tileWood).textureRect()
      expect(rect) != CGRect(x: 0, y: 0, width: 1, height: 1)
      expect(rect.minX) > 0
      expect(rect.minY) > 0
      expect(rect.maxX) < 1
      expect(rect.maxY) < 1
    }

    it("leaves the shadow's centre at one source pixel") {
      // 129 points across with cap insets of 64 leaves a one-pixel centre,
      // which is what keeps the soft shadow a 1 KB file at any drawn size.
      // Resizing the asset turns that stretched pixel into a stretched
      // gradient.
      let side = GalleryArt.texture(GalleryArt.shadowSoft).size().width
      expect(side - 64 * 2) == 1
    }

    it("resolves every sound in the target's bundle") {
      // `SoundEffectsPlayer` skips an effect whose file it cannot read and
      // `play(_:)` then returns silently, so a sound dropped from the bundle
      // is inaudible rather than a failure. This is where it fails: the URL
      // `GallerySound` falls back to does not exist.
      for sound in GallerySound.allCases {
        expect(FileManager.default.fileExists(atPath: sound.url.path)).to(
          beTrue(), description: "\(sound.rawValue).m4a")
      }
    }

    it("gives the tap two players and the rest one") {
      // One player can only be playing once. The tap is the effect a fast
      // second press can catch mid-note, so it gets the overlap; the modal's
      // two cannot overlap themselves.
      expect(GallerySound.tap.playerCount) == 2
      expect(GallerySound.whoosh.playerCount) == 1
      expect(GallerySound.confirm.playerCount) == 1
    }
  }
}
