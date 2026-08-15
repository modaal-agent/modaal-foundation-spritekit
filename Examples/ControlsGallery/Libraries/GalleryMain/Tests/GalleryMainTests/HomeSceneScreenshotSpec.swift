// Copyright (c) 2026 Modaal.dev
// Licensed under the MIT License. See LICENSE file for details.

@testable import GalleryMain
import Nimble
import Quick
import SpriteKit

final class HomeSceneScreenshotSpec: QuickSpec {
  static override func spec() {
    // The empty state ships with the harness itself: it proves the
    // render-compare-record loop end to end before any control page exists.
    it("renders the empty state as committed") {
      let size = CGSize(width: 750, height: 500)
      let scene = HomeScene(size: size, catalog: [], onSelect: { _ in })
      expect(verifyScreenshot(of: scene, size: size, named: "home-empty")).to(beNil())
    }
  }
}
