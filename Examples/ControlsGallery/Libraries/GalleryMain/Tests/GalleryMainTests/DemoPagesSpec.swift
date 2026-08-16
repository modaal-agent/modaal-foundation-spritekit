// Copyright (c) 2026 Modaal.dev
// Licensed under the MIT License. See LICENSE file for details.

@testable import GalleryMain
import ModaalSpriteKitSupport
import Nimble
import Quick
import SpriteKit

/// What each page has to keep doing as the controls it demonstrates change.
///
/// The pages are the framework's second consumer, so these are integration
/// tests: they drive the page's own buttons and sliders and read back what the
/// controls did, rather than re-testing the controls themselves.
final class DemoPagesSpec: QuickSpec {
  static override func spec() {
    let size = CGSize(width: 750, height: 500)

    func button(_ name: String, in scene: SKScene) -> Button? {
      scene.childNode(withName: name) as? Button
    }

    context("the shared page shell") {
      it("gives every page a back button that reports home") {
        for page in GalleryCatalog.pages {
          var returned = 0
          let scene = page.makeScene(size)
          (scene as? DemoScene)?.onBack = { returned += 1 }

          button("demo.back", in: scene)?.action?()

          expect(returned).to(equal(1), description: page.id)
        }
      }

      it("titles every page and labels its back button for automation") {
        for page in GalleryCatalog.pages {
          let scene = page.makeScene(size)
          expect(scene.childNode(withName: "demo.title")).toNot(
            beNil(), description: page.id)
          expect(button("demo.back", in: scene)?.accessibilityIdentifier)
            .to(equal("gallery.\(page.id).back"), description: page.id)
        }
      }

      it("re-lays every page when the scene resizes") {
        // Rotation. Nothing here should move off screen or keep a position
        // computed against the old geometry.
        for page in GalleryCatalog.pages {
          let scene = page.makeScene(size)
          let before = button("demo.back", in: scene)?.position

          scene.size = CGSize(width: 500, height: 750)

          let after = button("demo.back", in: scene)?.position
          expect(after).toNot(equal(before), description: page.id)
          expect(after?.y).to(beLessThan(750), description: page.id)
        }
      }
    } // context("the shared page shell")

    context("the tiled page") {
      func makeSUT() -> TiledBackgroundScene { TiledBackgroundScene(size: size) }

      it("covers the whole scene, chrome included") {
        // A background that stopped at the safe area would leave bare colour
        // under the notch and the home indicator.
        let sut = makeSUT()
        let fill = sut.childNode(withName: "tiled.fill") as? TiledNode
        expect(fill?.size) == size
      }

      it("starts on the shader path and swaps to the grid on request") {
        let sut = makeSUT()
        expect((sut.childNode(withName: "tiled.fill") as? TiledNode)?.resolvedMode)
          == .shader

        button("tiled.path", in: sut)?.action?()

        expect((sut.childNode(withName: "tiled.fill") as? TiledNode)?.resolvedMode)
          == .spriteGrid
      }

      it("renders the same picture on either path") {
        // The claim the page makes out loud, checked rather than asserted in a
        // caption: swapping the mechanism must not change a pixel.
        let sut = makeSUT()
        guard let shaded = render(scene: sut, size: size) else {
          fail("offscreen render failed")
          return
        }

        button("tiled.path", in: sut)?.action?()
        guard let gridded = render(scene: sut, size: size) else {
          fail("offscreen render failed after the swap")
          return
        }

        expect(meanChannelDifference(shaded, gridded)).to(beLessThan(1))
      }

      it("shrinks the tile to two rows for seam inspection") {
        let sut = makeSUT()
        expect((sut.childNode(withName: "tiled.fill") as? TiledNode)?.tileSize)
          == CGSize(width: 256, height: 256)

        button("tiled.seams", in: sut)?.action?()

        expect((sut.childNode(withName: "tiled.fill") as? TiledNode)?.tileSize)
          == CGSize(width: 250, height: 250)  // half the 500 pt height
      }
    } // context("the tiled page")

    context("the panels page") {
      func makeSUT() -> PanelsScene { PanelsScene(size: size) }

      it("resizes the panel from the sliders") {
        let sut = makeSUT()
        let panel = sut.childNode(withName: "panels.panel") as? NineSliceNode
        let before = panel?.size

        (sut.childNode(withName: "panels.width") as? Slider)?.setValue(1, notify: true)

        expect(panel?.size.width).to(beGreaterThan(before?.width ?? 0))
        expect(panel?.size.height) == before?.height
      }

      it("keeps the shadow a fixed margin outside the panel") {
        let sut = makeSUT()
        (sut.childNode(withName: "panels.width") as? Slider)?.setValue(0.8, notify: true)

        let panel = sut.childNode(withName: "panels.panel") as? NineSliceNode
        let shadow = sut.childNode(withName: "panels.shadow") as? NineSliceNode

        expect(shadow?.size.width) == (panel?.size.width ?? 0) + 36
        expect(shadow?.size.height) == (panel?.size.height ?? 0) + 36
        expect(shadow?.position) == panel?.position
      }

      it("never shrinks the panel past the size its caps need") {
        let sut = makeSUT()
        (sut.childNode(withName: "panels.width") as? Slider)?.setValue(0, notify: true)
        (sut.childNode(withName: "panels.height") as? Slider)?.setValue(0, notify: true)

        let panel = sut.childNode(withName: "panels.panel") as? NineSliceNode
        expect(panel?.size.width).to(beGreaterThanOrEqualTo(panel?.minimumSize.width ?? 0))
        expect(panel?.size.height).to(beGreaterThanOrEqualTo(panel?.minimumSize.height ?? 0))
      }
    } // context("the panels page")

    context("the progress page") {
      func makeSUT() -> ProgressScene { ProgressScene(size: size) }

      func bar(in scene: SKScene) -> ProgressBarNode? {
        scene.childNode(withName: "progress.bar") as? ProgressBarNode
      }

      it("steps by a tenth in each direction") {
        let sut = makeSUT()
        expect(bar(in: sut)?.progress).to(beCloseTo(0.35))

        button("progress.increment", in: sut)?.action?()
        expect(bar(in: sut)?.progress).to(beCloseTo(0.45))

        button("progress.decrement", in: sut)?.action?()
        expect(bar(in: sut)?.progress).to(beCloseTo(0.35))
      }

      it("clamps rather than running off either end") {
        let sut = makeSUT()
        for _ in 0..<12 {
          button("progress.increment", in: sut)?.action?()
        }
        expect(bar(in: sut)?.progress) == 1
      }

      it("reports full at once, before the fill has travelled") {
        // The readout is written straight after `setProgress(_:animated: true)`
        // returns, so it reads 100% while the fill is still moving. That the
        // mask lags is the node's own business and is pinned in its spec; what
        // this page has to get right is reading the value back at all.
        let sut = makeSUT()

        button("progress.animate", in: sut)?.action?()

        expect(bar(in: sut)?.progress) == 1
        let readout = sut.childNode(withName: "progress.readout") as? ThemedLabel
        expect(readout?.displayText).to(beginWith("100%"))
      }

      it("narrows the bar rather than overflowing a portrait screen") {
        let sut = makeSUT()
        expect(bar(in: sut)?.size.width) == 480

        sut.size = CGSize(width: 390, height: 750)

        expect(bar(in: sut)?.size.width) == 342  // 390 less the 48 pt margin
        expect(bar(in: sut)?.progress).to(beCloseTo(0.35))
      }
    } // context("the progress page")
  }
}
