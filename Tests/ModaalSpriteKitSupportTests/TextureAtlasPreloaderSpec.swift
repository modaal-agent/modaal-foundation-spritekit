// Copyright (c) 2026 Modaal.dev
// Licensed under the MIT License. See LICENSE file for details.

@testable import ModaalSpriteKitSupport
import Nimble
import Quick
import SpriteKit

final class TextureAtlasPreloaderSpec: QuickSpec {
  static override func spec() {
    context("nothing to preload") {
      it("still calls back, so a resources worker cannot stall") {
        // The splash gate waits on this completion. A path that silently skips
        // it leaves the app on the splash screen forever.
        var completed = false

        TextureAtlasPreloader().preload(atlases: [], completion: { completed = true })

        expect(completed) == true
      }
      it("calls back for an empty texture list too") {
        var completed = false

        TextureAtlasPreloader().preload(textures: [], completion: { completed = true })

        expect(completed) == true
      }
      it("calls back for an empty name list") {
        var completed = false

        TextureAtlasPreloader().preload(atlasesNamed: [], completion: { completed = true })

        expect(completed) == true
      }
    } // context("nothing to preload")

    context("an atlas that does not exist") {
      it("completes rather than failing") {
        // A misspelled atlas name shows up as missing artwork, not a stalled
        // launch.
        var completed = false

        TextureAtlasPreloader().preload(
          atlasesNamed: ["NoSuchAtlas"],
          completion: { completed = true })

        expect(waitForCondition { completed }) == true
      }
    } // context("an atlas that does not exist")

    context("completion thread") {
      it("calls back on the main thread") {
        // Callers go straight on to touch scene state.
        var finished = false
        var wasMain = false

        TextureAtlasPreloader().preload(
          textures: [SKTexture()],
          completion: {
            wasMain = Thread.isMainThread
            finished = true
          })

        expect(waitForCondition { finished }) == true
        expect(wasMain) == true
      }
    } // context("completion thread")
  }
}
