// Copyright (c) 2026 Modaal.dev
// Licensed under the MIT License. See LICENSE file for details.

@testable import ModaalSpriteKitSupport
import Combine
import Nimble
import Quick
import SpriteKit
import UIKit

final class TextInputNodeSpec: QuickSpec {
  static override func spec() {
    let viewSize = CGSize(width: 320, height: 480)
    let fieldSize = CGSize(width: 100, height: 40)

    let style = TextInputNode.Style(
      font: .systemFont(ofSize: 16),
      textColor: .white,
      tintColor: .cyan,
      placeholderColor: .gray,
      textInset: 8)

    /// A window-backed `SKView` with a presented scene, so `scene.view` is
    /// non-nil and the overlay has somewhere to be added.
    ///
    /// The scene is deliberately twice the view's size under `.fill`: a frame
    /// derived by hand instead of through the scene's own conversion is right
    /// at 1:1 and wrong here, so this is the configuration that catches it.
    func makePresentedScene() -> (SKScene, SKView, UIWindow) {
      let view = SKView(frame: CGRect(origin: .zero, size: viewSize))
      let window = UIWindow(frame: CGRect(origin: .zero, size: viewSize))
      window.addSubview(view)
      window.isHidden = false

      let scene = SKScene(size: CGSize(width: 640, height: 960))
      scene.scaleMode = .fill
      view.presentScene(scene)
      return (scene, view, window)
    }

    func makeSUT(placeholder: String = "Name") -> TextInputNode {
      TextInputNode(size: fieldSize, style: style, placeholder: placeholder)
    }

    context("the overlay's lifetime") {
      it("has none before it is synced") {
        expect(makeSUT().overlay).to(beNil())
      }
      it("attaches to the view on the first sync in a presented scene") {
        let (scene, view, window) = makePresentedScene()
        let sut = makeSUT()
        scene.addChild(sut)

        sut.syncOverlayFrame()

        expect(sut.overlay).toNot(beNil())
        expect(sut.overlay?.superview) === view
        _ = window
      }
      it("waits for a layout pass rather than handing UIKit a NaN frame") {
        // A scene presented before its view has been laid out has zero size,
        // and converting through it divides by that. `CALayer` raises on a NaN
        // position rather than drawing nothing, so this crashes; a scene
        // presented from `viewDidLoad` reaches it.
        let view = SKView(frame: .zero)
        let window = UIWindow(frame: CGRect(origin: .zero, size: viewSize))
        window.addSubview(view)
        let scene = SKScene(size: .zero)
        scene.scaleMode = .resizeFill
        view.presentScene(scene)

        let sut = makeSUT()
        scene.addChild(sut)
        sut.syncOverlayFrame()

        expect(sut.overlay).to(beNil())

        // And it attaches once the view has a size.
        view.frame = CGRect(origin: .zero, size: viewSize)
        scene.size = viewSize
        sut.syncOverlayFrame()

        expect(sut.overlay).toNot(beNil())
        _ = window
      }
      it("attaches nothing when the scene is not presented") {
        // There is no view to add a subview to, and no screen to place it on.
        let scene = SKScene(size: viewSize)
        let sut = makeSUT()
        scene.addChild(sut)

        sut.syncOverlayFrame()

        expect(sut.overlay).to(beNil())
      }
      it("keeps the same field across repeated syncs") {
        let (scene, _, window) = makePresentedScene()
        let sut = makeSUT()
        scene.addChild(sut)

        sut.syncOverlayFrame()
        let field = sut.overlay
        sut.syncOverlayFrame()

        expect(sut.overlay) === field
        _ = window
      }
      it("takes the field with it on removeFromParent") {
        let (scene, view, window) = makePresentedScene()
        let sut = makeSUT()
        scene.addChild(sut)
        sut.syncOverlayFrame()

        sut.removeFromParent()

        expect(sut.overlay).to(beNil())
        expect(view.subviews).to(beEmpty())
        _ = window
      }
      it("releases the field on removal") {
        // Without teardown, a field left in the view hierarchy outlives the
        // node that added it and keeps taking touches.
        let (scene, _, window) = makePresentedScene()
        weak var weakField: UITextField?

        autoreleasepool {
          let sut = makeSUT()
          scene.addChild(sut)
          sut.syncOverlayFrame()
          weakField = sut.overlay
          expect(weakField).toNot(beNil())
          sut.removeFromParent()
        }

        expect(weakField).to(beNil())
        _ = window
      }
      it("detaches the field on request, keeping the node in the scene") {
        // The scene-swap case: presenting another scene leaves this scene's
        // nodes in place, and the field is a subview of the view rather than
        // of anything the scene owns, so it stays on screen over whatever
        // comes next unless the scene calls this from `willMove(from:)`.
        let (scene, view, window) = makePresentedScene()
        let sut = makeSUT()
        scene.addChild(sut)
        sut.syncOverlayFrame()

        sut.detachOverlay()

        expect(sut.overlay).to(beNil())
        expect(view.subviews).to(beEmpty())
        expect(sut.parent) === scene
        _ = window
      }
      it("comes back with its text when the scene is presented again") {
        // Detaching is not `removeFromParent()`, so a scene presented a second
        // time comes back with its field.
        let (scene, _, window) = makePresentedScene()
        let sut = makeSUT()
        scene.addChild(sut)
        sut.syncOverlayFrame()
        sut.overlay?.text = "Ada"

        sut.detachOverlay()
        sut.syncOverlayFrame()

        expect(sut.overlay).toNot(beNil())
        expect(sut.overlay?.text) == "Ada"
        _ = window
      }
      it("drops the field when the node has left the presented scene") {
        let (scene, view, window) = makePresentedScene()
        let sut = makeSUT()
        scene.addChild(sut)
        sut.syncOverlayFrame()

        // Removed from the scene by way of the parent going, so the node's own
        // `removeFromParent()` override never runs.
        let container = SKNode()
        scene.addChild(container)
        sut.removeFromParent()
        container.addChild(sut)
        container.removeFromParent()
        sut.syncOverlayFrame()

        expect(sut.overlay).to(beNil())
        expect(view.subviews).to(beEmpty())
        _ = window
      }
    } // context("the overlay's lifetime")

    context("the overlay's frame") {
      it("lands where the node is, through the scene's own conversion") {
        // Scene 640x960 in a 320x480 view under `.fill` is a factor of two, and
        // the y axis flips on the way to the view. A 100x40 node centred at
        // (320, 480) therefore occupies (135, 230, 50, 20) in view space.
        let (scene, _, window) = makePresentedScene()
        let sut = makeSUT()
        sut.position = CGPoint(x: 320, y: 480)
        scene.addChild(sut)

        sut.syncOverlayFrame()

        let frame = sut.overlay?.frame
        expect(frame?.origin.x).to(beCloseTo(135, within: 0.001))
        expect(frame?.origin.y).to(beCloseTo(230, within: 0.001))
        expect(frame?.width).to(beCloseTo(50, within: 0.001))
        expect(frame?.height).to(beCloseTo(20, within: 0.001))
        _ = window
      }
      it("follows the node on the next sync") {
        let (scene, _, window) = makePresentedScene()
        let sut = makeSUT()
        sut.position = CGPoint(x: 320, y: 480)
        scene.addChild(sut)
        sut.syncOverlayFrame()
        let before = sut.overlay?.frame.origin.x

        sut.position = CGPoint(x: 420, y: 480)
        sut.syncOverlayFrame()

        expect(sut.overlay?.frame.origin.x).to(beCloseTo((before ?? 0) + 50, within: 0.001))
        _ = window
      }
    } // context("the overlay's frame")

    context("the text") {
      it("holds a value set before the field exists, and seeds it") {
        let (scene, _, window) = makePresentedScene()
        let sut = makeSUT()
        sut.text = "Ada"
        expect(sut.text) == "Ada"

        scene.addChild(sut)
        sut.syncOverlayFrame()

        expect(sut.overlay?.text) == "Ada"
        _ = window
      }
      it("writes through to the field once it exists") {
        let (scene, _, window) = makePresentedScene()
        let sut = makeSUT()
        scene.addChild(sut)
        sut.syncOverlayFrame()

        sut.text = "Grace"

        expect(sut.overlay?.text) == "Grace"
        expect(sut.text) == "Grace"
        _ = window
      }
      it("survives the field being detached and re-attached") {
        // A resize must not clear what the player typed.
        let (scene, _, window) = makePresentedScene()
        let sut = makeSUT()
        scene.addChild(sut)
        sut.syncOverlayFrame()
        sut.overlay?.text = "Katherine"

        sut.removeFromParent()
        scene.addChild(sut)
        sut.syncOverlayFrame()

        expect(sut.overlay?.text) == "Katherine"
        _ = window
      }
      it("emits on every keystroke") {
        let (scene, _, window) = makePresentedScene()
        let sut = makeSUT()
        scene.addChild(sut)
        sut.syncOverlayFrame()
        var received = [String]()
        let cancellable = sut.textPublisher.sink { received.append($0) }

        sut.overlay?.text = "A"
        sut.overlay?.sendActions(for: .editingChanged)
        sut.overlay?.text = "Ad"
        sut.overlay?.sendActions(for: .editingChanged)

        expect(received) == ["A", "Ad"]
        expect(sut.text) == "Ad"
        cancellable.cancel()
        _ = window
      }
      it("emits once when editing ends") {
        let (scene, _, window) = makePresentedScene()
        let sut = makeSUT()
        scene.addChild(sut)
        sut.syncOverlayFrame()
        var received = [String]()
        let cancellable = sut.editingEndedPublisher.sink { received.append($0) }

        sut.overlay?.text = "Ada"
        sut.overlay?.sendActions(for: .editingDidEnd)

        expect(received) == ["Ada"]
        cancellable.cancel()
        _ = window
      }
    } // context("the text")

    context("editing") {
      it("takes and gives up first responder") {
        let (scene, _, window) = makePresentedScene()
        let sut = makeSUT()
        scene.addChild(sut)

        sut.beginEditing()
        expect(sut.overlay?.isFirstResponder) == true

        sut.endEditing()
        expect(sut.overlay?.isFirstResponder) == false
        _ = window
      }
      it("attaches the field on the way, so a form can open onto the keyboard") {
        let (scene, _, window) = makePresentedScene()
        let sut = makeSUT()
        scene.addChild(sut)

        sut.beginEditing()

        expect(sut.overlay).toNot(beNil())
        _ = window
      }
    } // context("editing")

    context("styling") {
      it("pads the text off the border art drawn behind it") {
        let (scene, _, window) = makePresentedScene()
        let sut = makeSUT()
        scene.addChild(sut)
        sut.syncOverlayFrame()

        expect(sut.overlay?.leftView?.frame.width) == 8
        expect(sut.overlay?.leftViewMode) == .always
        _ = window
      }
      it("colours the placeholder itself, which a plain assignment does not") {
        let (scene, _, window) = makePresentedScene()
        let sut = makeSUT(placeholder: "Name")
        scene.addChild(sut)
        sut.syncOverlayFrame()

        let placeholder = sut.overlay?.attributedPlaceholder
        expect(placeholder?.string) == "Name"
        expect(
          placeholder?.attributes(at: 0, effectiveRange: nil)[.foregroundColor] as? UIColor)
          == UIColor.gray
        _ = window
      }
    } // context("styling")

    context("accessibility") {
      it("stays out of the tree, leaving the field as the only stop") {
        expect(makeSUT().isAccessibilityElement) == false
      }
      it("forwards the identifier and label to the field") {
        let (scene, _, window) = makePresentedScene()
        let sut = makeSUT()
        sut.accessibilityIdentifier = "form.name"
        sut.accessibilityLabel = "Your name"
        scene.addChild(sut)

        sut.syncOverlayFrame()

        expect(sut.overlay?.accessibilityIdentifier) == "form.name"
        expect(sut.overlay?.accessibilityLabel) == "Your name"
        _ = window
      }
      it("forwards them to a field that already exists") {
        let (scene, _, window) = makePresentedScene()
        let sut = makeSUT()
        scene.addChild(sut)
        sut.syncOverlayFrame()

        sut.accessibilityIdentifier = "form.email"
        sut.accessibilityLabel = "Your email"

        expect(sut.overlay?.accessibilityIdentifier) == "form.email"
        expect(sut.overlay?.accessibilityLabel) == "Your email"
        _ = window
      }
    } // context("accessibility")
  }
}
