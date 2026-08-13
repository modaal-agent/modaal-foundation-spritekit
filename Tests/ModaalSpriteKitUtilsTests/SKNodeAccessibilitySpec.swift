// Copyright (c) 2026 Modaal.dev
// Licensed under the MIT License. See LICENSE file for details.

@testable import ModaalSpriteKitUtils
import Nimble
import Quick
import SpriteKit
import UIKit

final class SKNodeAccessibilitySpec: QuickSpec {
  static override func spec() {
    let size = CGSize(width: 320, height: 480)

    /// A window-backed `SKView` with a presented scene, so `scene.view` is
    /// non-nil and the scene-to-view conversion has a real view to target.
    func makePresentedScene() -> (SKScene, SKView, UIWindow) {
      let view = SKView(frame: CGRect(origin: .zero, size: size))
      let window = UIWindow(frame: CGRect(origin: .zero, size: size))
      window.addSubview(view)
      window.isHidden = false

      let scene = SKScene(size: size)
      scene.scaleMode = .resizeFill
      view.presentScene(scene)
      return (scene, view, window)
    }

    context("off screen") {
      it("returns nil for a node in no scene") {
        let node = SKNode()
        expect(node.screenRect(of: CGRect(x: 0, y: 0, width: 10, height: 10))).to(beNil())
      }
      it("returns nil for a node in an unpresented scene") {
        let scene = SKScene(size: size)
        let node = SKNode()
        scene.addChild(node)
        expect(node.screenRect(of: CGRect(x: 0, y: 0, width: 10, height: 10))).to(beNil())
      }
    } // context("off screen")

    context("in a presented scene") {
      it("flips the y axis on the way to the screen") {
        // Scene coordinates run up, view coordinates run down. With the scene
        // filling the view one-to-one, a rect whose scene-space bottom edge is
        // y = 20 lands with its view-space *top* edge at 480 - 70 = 410.
        let (scene, _, window) = makePresentedScene()

        let rect = scene.screenRect(of: CGRect(x: 10, y: 20, width: 100, height: 50))

        expect(rect?.origin.x).to(beCloseTo(10))
        expect(rect?.origin.y).to(beCloseTo(410))
        expect(rect?.width).to(beCloseTo(100))
        expect(rect?.height).to(beCloseTo(50))
        _ = window
      }
      it("carries a child node's position into the conversion") {
        let (scene, _, window) = makePresentedScene()
        let node = SKNode()
        node.position = CGPoint(x: 50, y: 100)
        scene.addChild(node)

        // A 20x20 rect centred on the node sits at (40, 90)-(60, 110) in the
        // scene, so its view-space top edge is 480 - 110 = 370.
        let rect = node.screenRect(of: CGRect(x: -10, y: -10, width: 20, height: 20))

        expect(rect?.origin.x).to(beCloseTo(40))
        expect(rect?.origin.y).to(beCloseTo(370))
        expect(rect?.width).to(beCloseTo(20))
        expect(rect?.height).to(beCloseTo(20))
        _ = window
      }
      it("reports an axis-aligned bounding box for a rotated node") {
        let (scene, _, window) = makePresentedScene()
        let node = SKNode()
        node.position = CGPoint(x: 160, y: 240)
        node.zRotation = .pi / 2
        scene.addChild(node)

        // A quarter turn maps the 40x20 rect onto a 20x40 footprint; the
        // frame stays axis-aligned because accessibility frames always are.
        let rect = node.screenRect(of: CGRect(x: -20, y: -10, width: 40, height: 20))

        expect(rect?.width).to(beCloseTo(20, within: 0.001))
        expect(rect?.height).to(beCloseTo(40, within: 0.001))
        _ = window
      }
    } // context("in a presented scene")
  }
}
