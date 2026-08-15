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
  }
}
