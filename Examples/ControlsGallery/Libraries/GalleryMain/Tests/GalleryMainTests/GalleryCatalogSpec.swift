// Copyright (c) 2026 Modaal.dev
// Licensed under the MIT License. See LICENSE file for details.

@testable import GalleryMain
import Nimble
import Quick
import SpriteKit

final class GalleryCatalogSpec: QuickSpec {
  static override func spec() {
    // These hold for zero pages today and for every page added later; a new
    // page that breaks one of them is caught in the change that adds it.

    it("holds no duplicate page identifiers") {
      let ids = GalleryCatalog.pages.map(\.id)
      expect(Set(ids).count) == ids.count
    }

    it("makes every page's scene at the requested size") {
      let size = CGSize(width: 400, height: 300)
      for page in GalleryCatalog.pages {
        expect(page.makeScene(size).size).to(equal(size), description: page.id)
      }
    }

    it("builds every page on the shared shell, so every page has a way back") {
      // `GalleryRootViewController` hands the back closure to a `DemoScene`.
      // A page that subclasses `SKScene` directly compiles and presents, but
      // has no back button; this test fails it before it reaches a build.
      for page in GalleryCatalog.pages {
        expect(page.makeScene(CGSize(width: 400, height: 300)))
          .to(beAKindOf(DemoScene.self), description: page.id)
      }
    }

    it("names a screenshot reference for every page") {
      // The pairing the wave rule depends on: a page lands with its reference
      // in the same change, so a page with no committed PNG is a missing test,
      // not a passing suite.
      for page in GalleryCatalog.pages {
        expect(referenceScreenshotExists(named: "page-\(page.id)")).to(
          beTrue(), description: page.id)
      }
    }
  }
}
