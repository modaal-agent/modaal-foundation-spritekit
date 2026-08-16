// Copyright (c) 2026 Modaal.dev
// Licensed under the MIT License. See LICENSE file for details.

@testable import GalleryMain
import Nimble
import Quick
import SpriteKit

/// One rendered comparison per catalogued page.
///
/// This is where a texture-coordinate or layout regression in a control fails
/// in the same change that caused it: the unit tests above assert what the
/// nodes were told, and only these assert what came out.
///
/// Pages open at fixed values — the sliders and the progress bar have starting
/// positions chosen so a reference is a fixed picture rather than whatever the
/// last interaction left behind.
final class PageScreenshotSpec: QuickSpec {
  static override func spec() {
    let size = CGSize(width: 750, height: 500)

    for page in GalleryCatalog.pages {
      it("renders the \(page.id) page as committed") {
        let scene = page.makeScene(size)
        expect(verifyScreenshot(of: scene, size: size, named: "page-\(page.id)"))
          .to(beNil())
      }
    }
  }
}
