// Copyright (c) 2026 Modaal.dev
// Licensed under the MIT License. See LICENSE file for details.

@testable import GalleryMain
import ModaalSpriteKitSupport
import Nimble
import Quick
import SpriteKit
import UIKit

final class GalleryNavigationSpec: QuickSpec {
  static override func spec() {
    func makePage(id: String, title: String? = nil) -> GalleryPage {
      GalleryPage(id: id, title: title ?? id) { size in
        let scene = SKScene(size: size)
        scene.name = "page.\(id)"
        return scene
      }
    }

    func makeSUT(catalog: [GalleryPage]) -> (GalleryRootViewController, SKView) {
      let sut = GalleryRootViewController(catalog: catalog)
      sut.loadViewIfNeeded()
      return (sut, sut.view as! SKView)
    }

    context("home") {
      it("is presented on load, with one button per page in catalog order") {
        let (_, skView) = makeSUT(catalog: [makePage(id: "alpha"), makePage(id: "beta")])

        guard let home = skView.scene as? HomeScene else {
          fail("expected HomeScene, got \(String(describing: skView.scene))")
          return
        }
        let buttons = home.children.compactMap { $0 as? Button }
        expect(buttons.count) == 2
        expect(buttons.map(\.name)) == ["home.page.alpha", "home.page.beta"]
      }

      it("labels each page button for VoiceOver and UI automation") {
        let (_, skView) = makeSUT(catalog: [makePage(id: "alpha", title: "Alpha")])

        let button = skView.scene?.childNode(withName: "home.page.alpha") as? Button
        expect(button?.accessibilityLabel) == "Alpha"
        expect(button?.accessibilityIdentifier) == "gallery.home.alpha"
      }

      it("shows the empty hint instead of buttons when the catalog is empty") {
        let (_, skView) = makeSUT(catalog: [])

        let home = skView.scene as? HomeScene
        expect(home?.childNode(withName: "home.emptyHint")).toNot(beNil())
        expect(home?.children.compactMap { $0 as? Button }).to(beEmpty())
      }

      it("covers the whole scene with one tile, at both aspect ratios") {
        // The point of the tiled background: one 256 pt square covers a
        // portrait screen and a landscape one, with no second asset and no
        // choice made at runtime. It is re-sized, never rebuilt, so the pass
        // stays idempotent and the tile phase does not slide.
        let (_, skView) = makeSUT(catalog: [makePage(id: "alpha")])
        guard let home = skView.scene as? HomeScene else {
          fail("expected HomeScene, got \(String(describing: skView.scene))")
          return
        }
        let background = home.childNode(withName: "home.background") as? TiledNode
        expect(background?.tileSize) == CGSize(width: 256, height: 256)

        home.size = CGSize(width: 390, height: 844)
        expect(background?.size) == CGSize(width: 390, height: 844)

        home.size = CGSize(width: 844, height: 390)
        expect(background?.size) == CGSize(width: 844, height: 390)
        expect(home.children.compactMap { $0 as? TiledNode }.count).to(
          equal(1), description: "the pass must re-size the tile, not add another")
      }
    } // context("home")

    context("opening a page") {
      it("presents the scene the page's factory makes") {
        let (sut, skView) = makeSUT(catalog: [makePage(id: "alpha")])

        let button = skView.scene?.childNode(withName: "home.page.alpha") as? Button
        button?.action?()

        expect(skView.scene?.name) == "page.alpha"
        expect(skView.scene?.scaleMode) == .resizeFill
        // The button's action reaches the controller through a weak
        // reference; keep the controller alive past the tap.
        _ = sut
      }

      it("makes a fresh scene on every visit") {
        var made = 0
        let page = GalleryPage(id: "counting", title: "Counting") { size in
          made += 1
          return SKScene(size: size)
        }
        let (sut, _) = makeSUT(catalog: [page])

        sut.show(page)
        sut.showHome()
        sut.show(page)

        expect(made) == 2
      }
    } // context("opening a page")

    context("returning home") {
      it("presents a fresh HomeScene") {
        let (sut, skView) = makeSUT(catalog: [makePage(id: "alpha")])
        let firstHome = skView.scene

        sut.show(makePage(id: "alpha"))
        sut.showHome()

        expect(skView.scene).to(beAKindOf(HomeScene.self))
        expect(skView.scene) !== firstHome
      }

      it("leaves no UIKit overlay behind from the text input page") {
        // Regression: the field is a subview of the `SKView`, not of anything
        // the outgoing scene owns, so presenting Home over the page left it on
        // top of the menu, still taking touches. `TextInputScene` detaches it
        // from `willMove(from:)`; SpriteKit reports that transition to the
        // scene, not to the node.
        let page = GalleryPage(id: "textinput", title: "Text input") { size in
          TextInputScene(size: size)
        }
        let (sut, skView) = makeSUT(catalog: [page])
        // The controller presents from `viewDidLoad`, before any layout pass,
        // so the view is zero-sized until given a frame, and the node skips
        // placing a field against a zero-sized scene.
        skView.frame = CGRect(x: 0, y: 0, width: 375, height: 667)

        sut.show(page)
        expect(skView.subviews.compactMap { $0 as? UITextField }.count)
          .to(equal(1), description: "the page should put its field up")

        sut.showHome()

        expect(skView.subviews.compactMap { $0 as? UITextField }).to(beEmpty())
      }
    } // context("returning home")
  }
}
