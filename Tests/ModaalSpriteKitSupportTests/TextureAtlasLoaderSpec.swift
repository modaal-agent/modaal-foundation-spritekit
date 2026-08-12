// Copyright (c) 2026 Modaal.dev
// Licensed under the MIT License. See LICENSE file for details.

@testable import ModaalSpriteKitSupport
import Foundation
import Nimble
import Quick
import SpriteKit

final class TextureAtlasLoaderSpec: QuickSpec {
  static override func spec() {

    let loader = TextureAtlasLoader()

    // Load the fixture with page 1's map patched. Each of these produces a map
    // that is broken in one specific way, which is the only way to test that
    // the loader says *which* way.
    func loadPatched(_ patch: (inout [String: Any]) -> Void) throws -> LoadedAtlas {
      let root = try AtlasFixture.copiedAtlas()
      let mapURL = root.appendingPathComponent("Atlases/Fixture.1.json")
      var map = try JSONSerialization.jsonObject(with: Data(contentsOf: mapURL))
        as! [String: Any]
      patch(&map)
      try JSONSerialization.data(withJSONObject: map).write(to: mapURL)
      return try loader.loadAtlas(AtlasFixture.bundleDescriptor(at: root))
    }

    func errorFrom(_ body: () throws -> some Any) -> TextureAtlasError? {
      do {
        _ = try body()
        return nil
      } catch let error as TextureAtlasError {
        return error
      } catch {
        return nil
      }
    }

    context("an atlas in a package's own resource bundle") {
      it("loads — which is the path SKTextureAtlas cannot reach at all") {
        // `SKTextureAtlas(named:)` resolves against Bundle.main and has no
        // bundle-taking overload, so this is the whole reason the loader
        // exists. The fixture lives in the test target's own bundle.
        let atlas = try loader.loadAtlas(AtlasFixture.descriptor())

        expect(atlas.name) == "Fixture"
        expect(atlas.textureNames) == [
          "flat", "flat_alias", "padded", "spun", "spun_padded", "second_page",
        ]
      }

      it("reports one texture per page, so both can be preloaded") {
        // These go to TexturePreloading.preload(textures:) — the upload cost is
        // paid behind the splash, not on the frame that first draws a sprite.
        let atlas = try loader.loadAtlas(AtlasFixture.descriptor())

        expect(atlas.pageTextures).to(haveCount(2))
      }
    } // context("an atlas in a package's own resource bundle")

    context("looking a sprite up") {
      it("accepts the name with or without its image extension") {
        // TexturePacker's `trimSpriteNames` is off by default, so maps arrive
        // with extensions on the keys; the generated enum has them off.
        let atlas = try loader.loadAtlas(AtlasFixture.descriptor())

        expect(atlas.frame(for: "flat")).toNot(beNil())
        expect(atlas.frame(for: "flat.png")) == atlas.frame(for: "flat")
      }

      it("returns nil for a name it does not have, rather than trapping") {
        // Resource lookups run on the path the splash gate is waiting on. A
        // trap here is a dead app; a nil is a missing sprite.
        let atlas = try loader.loadAtlas(AtlasFixture.descriptor())

        expect(atlas.spriteNode(for: "no-such-sprite")).to(beNil())
        expect(atlas.texture(named: "no-such-sprite")).to(beNil())
        expect(atlas.frame(for: "no-such-sprite")).to(beNil())
      }
    } // context("looking a sprite up")

    context("the cheap texture path") {
      it("serves a flat sprite") {
        let atlas = try loader.loadAtlas(AtlasFixture.descriptor())

        expect(atlas.texture(named: "flat")).toNot(beNil())
      }

      it("refuses a rotated or trimmed sprite rather than returning a wrong image") {
        // An SKTexture is an axis-aligned sub-rect and cannot express either.
        // Returning one anyway would draw the sprite sideways, or without the
        // margin the artist drew, with nothing to say so.
        let atlas = try loader.loadAtlas(AtlasFixture.descriptor())

        expect(atlas.texture(named: "spun")).to(beNil())
        expect(atlas.texture(named: "padded")).to(beNil())
        expect(atlas.spriteNode(for: "spun")).toNot(beNil())
        expect(atlas.spriteNode(for: "padded")).toNot(beNil())
      }
    } // context("the cheap texture path")

    context("a rotated frame's geometry") {
      it("transposes the frame to get the rect on the page") {
        // `frame` stays in source orientation; the pixels span frame.h across
        // and frame.w down. Reading it the other way does not throw — it
        // reports false overlaps and false out-of-bounds on a valid map.
        let atlas = try loader.loadAtlas(AtlasFixture.descriptor())
        let spun = atlas.frame(for: "spun")

        expect(spun?.frame) == AtlasRect(x: 1, y: 15, w: 16, h: 28)
        expect(spun?.sheetRect) == AtlasRect(x: 1, y: 15, w: 28, h: 16)
      }

      it("leaves an unrotated frame alone") {
        let atlas = try loader.loadAtlas(AtlasFixture.descriptor())
        let flat = atlas.frame(for: "flat")

        expect(flat?.sheetRect) == flat?.frame
      }
    } // context("a rotated frame's geometry")

    context("a sprite node") {
      it("is sized to what the artist drew, not to what was packed") {
        // A trimmed sprite occupies less of the page than it was drawn at.
        // Laying out against the packed size shifts it by half its margin.
        let atlas = try loader.loadAtlas(AtlasFixture.descriptor())

        expect(atlas.spriteNode(for: "padded")?.logicalSize) == CGSize(width: 24, height: 24)
        expect(atlas.spriteNode(for: "spun")?.logicalSize) == CGSize(width: 16, height: 28)
      }

      it("keeps the rotation off the node the caller holds") {
        // The ∓90° lives one level down so a caller's own zRotation composes
        // instead of fighting it.
        let atlas = try loader.loadAtlas(AtlasFixture.descriptor())
        let node = atlas.spriteNode(for: "spun")

        expect(node?.zRotation) == 0
        expect(node?.imageNode.zRotation).to(beCloseTo(CGFloat.pi / 2))
      }

      it("tints through to the node that carries the texture") {
        // Artwork authored white-with-alpha is coloured from the theme rather
        // than shipped once per colour.
        let atlas = try loader.loadAtlas(AtlasFixture.descriptor())
        let node = atlas.spriteNode(for: "flat")?.tint(.red)

        expect(node?.imageNode.colorBlendFactor) == 1
      }
    } // context("a sprite node")

    context("an atlas that is not there") {
      it("says so, naming the atlas and the bundle") {
        let error = errorFrom {
          try loader.loadAtlas(
            AtlasDescriptor(name: "Missing", bundle: .module, subdirectory: "Fixtures/Atlases"))
        }

        guard case let .atlasNotFound(name, _) = error else {
          fail("expected an atlas-not-found error, got \(String(describing: error))")
          return
        }
        expect(name) == "Missing"
        expect(error?.description).to(contain("Missing.1.json"))
      }
    } // context("an atlas that is not there")

    context("a map that is not what it should be") {
      it("rejects a map that is not JSON at all") {
        let root = try AtlasFixture.copiedAtlas()
        try Data("not json".utf8)
          .write(to: root.appendingPathComponent("Atlases/Fixture.1.json"))

        let error = errorFrom {
          try loader.loadAtlas(AtlasFixture.bundleDescriptor(at: root))
        }

        guard case .malformedMap = error else {
          fail("expected a malformed-map error, got \(String(describing: error))")
          return
        }
      }

      it("rejects a map with no record of how its page is encoded") {
        // Without meta.modaal there is no way to know the page is
        // premultiplied, and loading a straight-alpha page as premultiplied
        // puts a dark fringe around every sprite that reads as bad artwork.
        let error = errorFrom {
          try loadPatched { map in
            var meta = map["meta"] as! [String: Any]
            meta["modaal"] = nil
            map["meta"] = meta
          }
        }

        expect(error?.description).to(contain("atlaspack convert"))
      }

      it("rejects a page recorded as straight alpha") {
        let error = errorFrom {
          try loadPatched { map in
            var meta = map["meta"] as! [String: Any]
            var modaal = meta["modaal"] as! [String: Any]
            modaal["premultiplied"] = false
            meta["modaal"] = modaal
            map["meta"] = meta
          }
        }

        guard case .unsupportedPageColor = error else {
          fail("expected a colour error, got \(String(describing: error))")
          return
        }
      }

      it("rejects a map whose page dimensions disagree with the page") {
        // The map and the page came from different runs. Every sprite would be
        // placed slightly wrong, and nothing else would notice.
        let error = errorFrom {
          try loadPatched { map in
            var meta = map["meta"] as! [String: Any]
            meta["size"] = ["w": 128, "h": 64]
            map["meta"] = meta
          }
        }

        expect(error)
          == .pageSizeMismatch(
            file: "Fixture.1.pvr", map: AtlasSize(w: 128, h: 64),
            page: AtlasSize(w: 64, h: 64))
      }

      it("rejects a frame that runs off the page") {
        let error = errorFrom {
          try loadPatched { map in
            var frames = map["frames"] as! [String: Any]
            var frame = frames["flat.png"] as! [String: Any]
            frame["frame"] = ["x": 60, "y": 1, "w": 20, "h": 12]
            frames["flat.png"] = frame
            map["frames"] = frames
          }
        }

        guard case let .frameOutOfBounds(sprite, _, _, _) = error else {
          fail("expected an out-of-bounds error, got \(String(describing: error))")
          return
        }
        expect(sprite) == "flat"
      }

      it("rejects two names that collide once the extension is stripped") {
        let error = errorFrom {
          try loadPatched { map in
            var frames = map["frames"] as! [String: Any]
            frames["flat"] = frames["flat.png"]
            map["frames"] = frames
          }
        }

        expect(error) == .duplicateName("flat", file: "Fixture.1.json")
      }

      it("refuses a non-default pivot by name instead of guessing") {
        // Whether a producer measures pivot y from the top or the bottom is
        // not settled, both readings are self-consistent, and pivot moves no
        // pixel — so a wrong guess cannot be caught by looking at the result.
        let error = errorFrom {
          try loadPatched { map in
            var frames = map["frames"] as! [String: Any]
            var frame = frames["flat.png"] as! [String: Any]
            frame["pivot"] = ["x": 0.0, "y": 0.0]
            frames["flat.png"] = frame
            map["frames"] = frames
          }
        }

        expect(error) == .unsupportedPivot(sprite: "flat", file: "Fixture.1.json")
      }

      it("accepts the default pivot, which is what a packer stamps on every frame") {
        // Turning on "write pivot points" adds pivot to *every* frame, so
        // rejecting the key outright would fail an ordinary export.
        let atlas = try loadPatched { map in
          var frames = map["frames"] as! [String: Any]
          var frame = frames["flat.png"] as! [String: Any]
          frame["pivot"] = ["x": 0.5, "y": 0.5]
          frames["flat.png"] = frame
          map["frames"] = frames
        }

        expect(atlas.frame(for: "flat")).toNot(beNil())
      }

      it("ignores keys it does not know, so another packer's extras still load") {
        let atlas = try loadPatched { map in
          var meta = map["meta"] as! [String: Any]
          meta["smartupdate"] = "$TexturePacker:SmartUpdate:deadbeef$"
          map["meta"] = meta
        }

        expect(atlas.textureNames).to(contain("flat"))
      }
    } // context("a map that is not what it should be")
  }
}
