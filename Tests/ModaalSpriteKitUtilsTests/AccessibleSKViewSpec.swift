// Copyright (c) 2026 Modaal.dev
// Licensed under the MIT License. See LICENSE file for details.

@testable import ModaalSpriteKitUtils
import Nimble
import Quick
import SpriteKit
import UIKit

/// The test host loads no accessibility runtime, so a label is no element by
/// itself here, and SpriteKit and UIKit report empty frames for what has none
/// assigned. Where a test needs either, it sets it.
final class AccessibleSKViewSpec: QuickSpec {
  static override func spec() {
    let size = CGSize(width: 320, height: 480)

    /// A window-backed view with a presented scene. Scene coordinates start at
    /// the bottom left, so a larger `y` is higher on the screen.
    @MainActor
    func makePresentedScene() -> (SKScene, AccessibleSKView, UIWindow) {
      let view = AccessibleSKView(frame: CGRect(origin: .zero, size: size))
      let window = UIWindow(frame: CGRect(origin: .zero, size: size))
      window.addSubview(view)
      window.isHidden = false

      let scene = SKScene(size: size)
      scene.scaleMode = .resizeFill
      view.presentScene(scene)
      return (scene, view, window)
    }

    @MainActor
    @discardableResult
    func addControl(
      _ label: String,
      at position: CGPoint = CGPoint(x: 160, y: 240),
      size: CGSize = CGSize(width: 60, height: 40),
      to parent: SKNode) -> ControlNode {
        let control = ControlNode(color: .red, size: size)
        control.position = position
        control.isAccessibilityElement = true
        control.accessibilityLabel = label
        parent.addChild(control)
        return control
      }

    @MainActor
    func labels(in view: AccessibleSKView) -> [String?] {
      (view.accessibilityElements ?? []).map { ($0 as? NSObject)?.accessibilityLabel }
    }

    /// Converting through a scene leaves the last digits off.
    @MainActor
    func expectFrame(
      of element: UIAccessibilityElement, near expected: CGRect, line: UInt = #line) {
        let frame = element.accessibilityFrame
        expect(line: line, [frame.minX, frame.minY, frame.width, frame.height]).to(
          beCloseTo([expected.minX, expected.minY, expected.width, expected.height], within: 0.01))
      }

    context("the list") {
      it("holds the scene's elements and none of its other nodes") {
        let (scene, view, window) = makePresentedScene()
        let group = SKNode()
        scene.addChild(group)
        scene.addChild(SKSpriteNode(color: .green, size: size))
        addControl("Play", to: group)

        expect(labels(in: view)) == ["Play"]
        _ = window
      }
      it("hands out stand-ins, never a node") {
        // iOS keeps a strong reference to what it is handed.
        let (scene, view, window) = makePresentedScene()
        addControl("Play", at: CGPoint(x: 160, y: 300), to: scene)
        addControl("Settings", at: CGPoint(x: 160, y: 200), to: scene)

        expect(view.accessibilityElements).to(haveCount(2))
        for element in view.accessibilityElements ?? [] {
          expect(element is SKNode) == false
          expect(element is UIAccessibilityElement) == true
        }
        _ = window
      }
      it("treats a control's contents as part of the control") {
        // A button's title is a label of its own. Listed beside the button it
        // would be read twice.
        let (scene, view, window) = makePresentedScene()
        let button = addControl("Play", to: scene)
        addControl("Its title", at: .zero, to: button)

        expect(labels(in: view)) == ["Play"]
        _ = window
      }
      it("follows the scene without being told") {
        let (scene, view, window) = makePresentedScene()
        let play = addControl("Play", at: CGPoint(x: 160, y: 300), to: scene)
        expect(labels(in: view)) == ["Play"]

        addControl("Settings", at: CGPoint(x: 160, y: 200), to: scene)
        expect(labels(in: view)) == ["Play", "Settings"]

        play.removeFromParent()
        expect(labels(in: view)) == ["Settings"]
        _ = window
      }
      it("leaves out what is hidden, with everything inside it") {
        let (scene, view, window) = makePresentedScene()

        let hidden = SKNode()
        hidden.isHidden = true
        addControl("In a hidden node", to: hidden)

        let transparent = SKNode()
        transparent.alpha = 0
        addControl("In a transparent node", to: transparent)

        // Assigning `accessibilityElementsHidden` does not last on an `SKNode`,
        // so a node type that means it overrides the property.
        let closed = ClosedNode()
        addControl("In a node that hides its elements", to: closed)

        for node in [hidden, transparent, closed] { scene.addChild(node) }

        expect(labels(in: view)).to(beEmpty())
        _ = window
      }
      it("is empty while there is no scene") {
        expect(AccessibleSKView(frame: .zero).accessibilityElements).to(beEmpty())
      }
      it("is the caller's while one is assigned") {
        let (scene, view, window) = makePresentedScene()
        addControl("Play", to: scene)
        let own = UIAccessibilityElement(accessibilityContainer: view)
        own.accessibilityLabel = "The caller's"

        view.accessibilityElements = [own]
        expect(labels(in: view)) == ["The caller's"]

        view.accessibilityElements = nil
        expect(labels(in: view)) == ["Play"]
        _ = window
      }
    } // context("the list")

    context("a list given to a node") {
      it("takes the place of its children, in the order it was given") {
        let (scene, view, window) = makePresentedScene()
        addControl("Before", at: CGPoint(x: 160, y: 440), to: scene)
        let columns = SKNode()
        scene.addChild(columns)
        let first = addControl("Left, top", at: CGPoint(x: 80, y: 300), to: columns)
        let third = addControl("Right, top", at: CGPoint(x: 240, y: 300), to: columns)
        let second = addControl("Left, bottom", at: CGPoint(x: 80, y: 200), to: columns)
        addControl("Not in the list", at: CGPoint(x: 240, y: 200), to: columns)
        addControl("After", at: CGPoint(x: 160, y: 40), to: scene)

        columns.accessibilityElements = [first, second, third]

        expect(labels(in: view)) == ["Before", "Left, top", "Left, bottom", "Right, top", "After"]
        for element in view.accessibilityElements ?? [] {
          expect(element is SKNode) == false
        }
        _ = window
      }
      it("has the place of the rect around all of it") {
        let (scene, view, window) = makePresentedScene()
        let panel = SKNode()
        scene.addChild(panel)
        let total = addControl("Total", at: CGPoint(x: 80, y: 100), to: panel)
        let items = addControl("Items", at: CGPoint(x: 80, y: 400), to: panel)
        addControl("Help", at: CGPoint(x: 240, y: 300), to: scene)

        // Read from the bottom, and still before what is below the panel's top.
        panel.accessibilityElements = [total, items]

        expect(labels(in: view)) == ["Total", "Items", "Help"]
        _ = window
      }
      it("keeps everything inside the node out when it is empty") {
        let (scene, view, window) = makePresentedScene()
        addControl("Play", to: scene)
        let covered = SKNode()
        covered.accessibilityElements = []
        scene.addChild(covered)
        addControl("Covered", at: CGPoint(x: 160, y: 100), to: covered)

        expect(labels(in: view)) == ["Play"]

        covered.accessibilityElements = nil
        expect(labels(in: view)) == ["Play", "Covered"]
        _ = window
      }
      it("can be the scene's, and goes with the scene") {
        let (scene, view, window) = makePresentedScene()
        let group = SKNode()
        scene.addChild(group)
        addControl("In a group, below", at: CGPoint(x: 160, y: 100), to: group)
        addControl("In a group, above", at: CGPoint(x: 160, y: 200), to: group)
        let title = addControl("Title", at: CGPoint(x: 160, y: 300), to: scene)
        scene.accessibilityElements = [group, title]

        expect(labels(in: view)) == ["In a group, above", "In a group, below", "Title"]

        let next = SKScene(size: size)
        view.presentScene(next)
        addControl("Back", to: next)
        expect(labels(in: view)) == ["Back"]
        _ = window
      }
      it("leaves out what is hidden, and what has left the scene") {
        let (scene, view, window) = makePresentedScene()
        let closed = SKNode()
        closed.isHidden = true
        scene.addChild(closed)
        let inside = addControl("In a hidden node", to: closed)
        let gone = addControl("Gone", to: scene)
        let play = addControl("Play", to: scene)
        scene.accessibilityElements = [inside, gone, play]
        gone.removeFromParent()

        expect(labels(in: view)) == ["Play"]
        _ = window
      }
      it("names each element once") {
        // iOS asks for the index of an element, and a second occurrence has none
        // of its own.
        let (scene, view, window) = makePresentedScene()
        let group = SKNode()
        scene.addChild(group)
        let play = addControl("Play", to: group)
        let own = UIAccessibilityElement(accessibilityContainer: view)
        own.accessibilityLabel = "The caller's"

        group.accessibilityElements = [play, group, own, play, own]

        expect(labels(in: view)) == ["Play", "The caller's"]
        _ = window
      }
      it("may hold a stand-in, which is its node there") {
        let (scene, view, window) = makePresentedScene()
        let settings = addControl("Settings", at: CGPoint(x: 160, y: 300), to: scene)
        let play = addControl("Play", at: CGPoint(x: 160, y: 200), to: scene)
        scene.accessibilityElements = [play, settings].map { view.accessibilityElement(for: $0) }

        expect(labels(in: view)) == ["Play", "Settings"]

        settings.isHidden = true
        expect(labels(in: view)) == ["Play"]
        _ = window
      }
      it("gives a subview its place") {
        let (scene, view, window) = makePresentedScene()
        let field = UITextField(frame: CGRect(x: 100, y: 20, width: 120, height: 40))
        field.accessibilityLabel = "Name"
        field.accessibilityFrame = field.frame
        view.addSubview(field)
        let play = addControl("Play", at: CGPoint(x: 160, y: 100), to: scene)
        expect(labels(in: view)) == ["Name", "Play"]

        scene.accessibilityElements = [play, field]
        expect(labels(in: view)) == ["Play", "Name"]

        field.isHidden = true
        expect(labels(in: view)) == ["Play"]
        _ = window
      }
    } // context("a list given to a node")

    context("reading order") {
      it("reads rows from the top, each from the left") {
        let (scene, view, window) = makePresentedScene()
        addControl("Bottom", at: CGPoint(x: 160, y: 100), to: scene)
        addControl("Middle right", at: CGPoint(x: 260, y: 240), to: scene)
        addControl("Middle left", at: CGPoint(x: 60, y: 240), to: scene)
        addControl("Top", at: CGPoint(x: 160, y: 400), to: scene)

        expect(labels(in: view)) == ["Top", "Middle left", "Middle right", "Bottom"]
        _ = window
      }
      it("keeps controls of different heights in one row") {
        // Aligned on their middles, as a caption beside a switch is. Their tops
        // differ by 10 points, so an order by `minY` alone would read the
        // right-hand one first.
        let (scene, view, window) = makePresentedScene()
        addControl(
          "Caption", at: CGPoint(x: 60, y: 240), size: CGSize(width: 80, height: 20), to: scene)
        addControl(
          "Switch", at: CGPoint(x: 260, y: 240), size: CGSize(width: 60, height: 40), to: scene)

        expect(labels(in: view)) == ["Caption", "Switch"]
        _ = window
      }
      it("does not pull two rows into one beside a tall control") {
        let (scene, view, window) = makePresentedScene()
        addControl(
          "Tall", at: CGPoint(x: 280, y: 240), size: CGSize(width: 40, height: 300), to: scene)
        addControl("Second", at: CGPoint(x: 60, y: 160), to: scene)
        addControl("First", at: CGPoint(x: 100, y: 320), to: scene)

        expect(labels(in: view)) == ["Tall", "First", "Second"]
        _ = window
      }
      it("reads each row from the right in a right-to-left layout") {
        let (scene, view, window) = makePresentedScene()
        view.semanticContentAttribute = .forceRightToLeft
        addControl("Left", at: CGPoint(x: 60, y: 240), to: scene)
        addControl("Right", at: CGPoint(x: 260, y: 240), to: scene)

        expect(labels(in: view)) == ["Right", "Left"]
        _ = window
      }
    } // context("reading order")

    context("subviews") {
      it("are listed in their place among the nodes") {
        // A text field held over the scene is a subview, and `UIView` stops
        // looking at subviews once `accessibilityElements` answers.
        let (scene, view, window) = makePresentedScene()
        addControl("Above", at: CGPoint(x: 160, y: 400), to: scene)
        addControl("Below", at: CGPoint(x: 160, y: 80), to: scene)
        let field = UITextField(frame: CGRect(x: 100, y: 200, width: 120, height: 40))
        field.accessibilityLabel = "Name"
        field.accessibilityFrame = field.frame
        view.addSubview(field)

        expect(labels(in: view)) == ["Above", "Name", "Below"]
        expect(view.accessibilityElements?[1] as? UITextField) === field
        _ = window
      }
      it("are left out while they are hidden") {
        let (_, view, window) = makePresentedScene()
        let field = UITextField(frame: CGRect(x: 100, y: 200, width: 120, height: 40))
        field.isHidden = true
        view.addSubview(field)

        expect(view.accessibilityElements).to(beEmpty())
        _ = window
      }
    } // context("subviews")

    context("a modal node") {
      @MainActor
      func makeModal(
        _ label: String, zPosition: CGFloat, in parent: SKNode) -> SKNode {
          let modal = SKNode()
          modal.zPosition = zPosition
          modal.accessibilityViewIsModal = true
          parent.addChild(modal)
          addControl(label, to: modal)
          return modal
        }

      it("is all there is while it is up") {
        let (scene, view, window) = makePresentedScene()
        addControl("Play", to: scene)
        let modal = makeModal("Close", zPosition: 1, in: scene)

        expect(labels(in: view)) == ["Close"]

        modal.removeFromParent()
        expect(labels(in: view)) == ["Play"]
        _ = window
      }
      it("counts only while it is visible") {
        let (scene, view, window) = makePresentedScene()
        addControl("Play", to: scene)
        makeModal("Close", zPosition: 1, in: scene).isHidden = true

        expect(labels(in: view)) == ["Play"]
        _ = window
      }
      it("gives way to the one drawn above it") {
        // Added first and lifted by its parent, so neither the order of the
        // nodes nor a node's own `zPosition` gives the answer.
        let (scene, view, window) = makePresentedScene()
        let layer = SKNode()
        layer.zPosition = 100
        scene.addChild(layer)
        _ = makeModal("On top", zPosition: 1, in: layer)
        _ = makeModal("Beneath", zPosition: 50, in: scene)

        expect(labels(in: view)) == ["On top"]
        _ = window
      }
      it("comes before a list given to the scene") {
        let (scene, view, window) = makePresentedScene()
        scene.accessibilityElements = [addControl("Play", to: scene)]
        let modal = makeModal("Close", zPosition: 1, in: scene)

        expect(labels(in: view)) == ["Close"]

        modal.accessibilityElements = []
        expect(labels(in: view)).to(beEmpty())
        _ = window
      }
    } // context("a modal node")

    context("a stand-in") {
      it("is one object per node, from one read to the next") {
        // VoiceOver keeps its place by the object it is on.
        let (scene, view, window) = makePresentedScene()
        let play = addControl("Play", to: scene)

        let first = view.accessibilityElements?.first as? UIAccessibilityElement
        let second = view.accessibilityElements?.first as? UIAccessibilityElement

        expect(first).toNot(beNil())
        expect(second) === first
        expect(view.accessibilityElement(for: play)) === first
        expect(play.accessibilityStandIn) === first
        _ = window
      }
      it("is not there for a node that no such view presents") {
        let (scene, _, window) = makePresentedScene()
        let play = addControl("Play", to: scene)
        play.removeFromParent()
        expect(play.accessibilityStandIn).to(beNil())

        let plainView = SKView(frame: CGRect(origin: .zero, size: size))
        let plainScene = SKScene(size: size)
        plainView.presentScene(plainScene)
        plainScene.addChild(play)
        expect(play.accessibilityStandIn).to(beNil())
        _ = window
      }
      it("says what its node says, as the node changes") {
        let (scene, view, window) = makePresentedScene()
        let node = addControl("Volume", to: scene)
        node.accessibilityIdentifier = "settings.volume"
        node.accessibilityValue = "30%"
        node.accessibilityHint = "Swipe up or down"
        node.accessibilityTraits = .adjustable
        node.accessibilityLanguage = "en-GB"
        node.accessibilityUserInputLabels = ["Volume", "Loudness"]
        node.accessibilityRespondsToUserInteraction = false

        let element = view.accessibilityElement(for: node)

        expect(element.isAccessibilityElement) == true
        expect(element.accessibilityLabel) == "Volume"
        expect(element.accessibilityIdentifier) == "settings.volume"
        expect(element.accessibilityValue) == "30%"
        expect(element.accessibilityHint) == "Swipe up or down"
        expect(element.accessibilityTraits) == .adjustable
        expect(element.accessibilityLanguage) == "en-GB"
        expect(element.accessibilityUserInputLabels) == ["Volume", "Loudness"]
        expect(element.accessibilityRespondsToUserInteraction) == false
        expectFrame(of: element, near: CGRect(x: 130, y: 220, width: 60, height: 40))

        node.accessibilityValue = "40%"
        node.isAccessibilityElement = false
        node.position.x = 200

        expect(element.accessibilityValue) == "40%"
        expect(element.isAccessibilityElement) == false
        expectFrame(of: element, near: CGRect(x: 170, y: 220, width: 60, height: 40))
        _ = window
      }
      it("says what its node's class says, and not what was assigned before") {
        // UIKit answers an attributed text with the one that was assigned, and
        // VoiceOver takes the attributed text before the plain one.
        let (scene, view, window) = makePresentedScene()
        let node = SpokenNode(color: .red, size: CGSize(width: 60, height: 40))
        node.accessibilityLabel = "Swipe with 2 fingers"
        node.accessibilityValue = "0 of 2"
        node.accessibilityHint = "Opens Settings"
        scene.addChild(node)
        let element = view.accessibilityElement(for: node)
        expect(element.accessibilityAttributedLabel?.string) == "Swipe with 2 fingers"

        node.spoken = "Swipe with 3 fingers"

        expect(element.accessibilityLabel) == "Swipe with 3 fingers"
        expect(element.accessibilityValue) == "Swipe with 3 fingers"
        expect(element.accessibilityHint) == "Swipe with 3 fingers"
        for attributed in [
          element.accessibilityAttributedLabel, element.accessibilityAttributedValue,
          element.accessibilityAttributedHint,
        ] {
          expect(attributed?.string ?? "Swipe with 3 fingers") == "Swipe with 3 fingers"
        }
        _ = window
      }
      it("passes on how a text is to be spoken") {
        let (scene, view, window) = makePresentedScene()
        let node = addControl("Code", to: scene)
        let spelledOut = NSAttributedString(
          string: "A1B2", attributes: [.accessibilitySpeechSpellOut: true])
        node.accessibilityAttributedLabel = spelledOut
        node.accessibilityAttributedValue = spelledOut
        node.accessibilityAttributedHint = spelledOut
        let element = view.accessibilityElement(for: node)

        expect(element.accessibilityAttributedLabel) == spelledOut
        expect(element.accessibilityAttributedValue) == spelledOut
        expect(element.accessibilityAttributedHint) == spelledOut
        _ = window
      }
      it("says what few nodes say, too") {
        let (scene, view, window) = makePresentedScene()
        let node = addControl("Log", to: scene)
        node.accessibilityAttributedUserInputLabels = [NSAttributedString(string: "Journal")]
        node.accessibilityTextualContext = .console
        node.accessibilityCustomContent = [AXCustomContent(label: "Lines", value: "12")]
        let element = view.accessibilityElement(for: node)

        expect(element.accessibilityAttributedUserInputLabels.map(\.string)) == ["Journal"]
        expect(element.accessibilityTextualContext) == .console
        expect((element as? AXCustomContentProvider)?.accessibilityCustomContent.map(\.value))
          == ["12"]

        if #available(iOS 17.0, *) {
          node.accessibilityDirectTouchOptions = .silentOnTouch
          expect(element.accessibilityDirectTouchOptions) == .silentOnTouch
        }
        if #available(iOS 18.0, *) {
          node.accessibilityExpandedStatus = .collapsed
          expect(element.accessibilityExpandedStatus) == .collapsed
        }
        _ = window
      }
      it("hands VoiceOver's actions to its node") {
        let (scene, view, window) = makePresentedScene()
        let node = addControl("Volume", to: scene)
        node.accessibilityCustomActions = [UIAccessibilityCustomAction(name: "Mute") { _ in true }]
        let element = view.accessibilityElement(for: node)

        expect(element.accessibilityActivate()) == true
        element.accessibilityIncrement()
        element.accessibilityDecrement()
        expect(element.accessibilityScroll(.down)) == true
        expect(element.accessibilityPerformEscape()) == true
        expect(element.accessibilityPerformMagicTap()) == true
        element.accessibilityElementDidBecomeFocused()
        element.accessibilityElementDidLoseFocus()

        expect(node.received) == [
          "activate", "increment", "decrement", "scroll", "escape", "magic tap", "focused",
          "unfocused",
        ]
        expect(element.accessibilityCustomActions?.map(\.name)) == ["Mute"]

        if #available(iOS 17.0, *) {
          expect(element.accessibilityZoomIn(at: .zero)) == true
          expect(element.accessibilityZoomOut(at: .zero)) == true
          expect(node.received.suffix(2)) == ["zoom in", "zoom out"]
        }
        _ = window
      }
      it("offers what the nodes around its node have") {
        // iOS asks an element's containers, and a stand-in's container is the
        // view.
        let (scene, view, window) = makePresentedScene()
        let panel = SKNode()
        scene.addChild(panel)
        let node = addControl("Save", to: panel)
        for (owner, name) in [(node, "Its own"), (panel, "The panel's"), (scene, "The scene's")] {
          owner.accessibilityCustomActions = [UIAccessibilityCustomAction(name: name) { _ in true }]
          owner.accessibilityCustomRotors = [UIAccessibilityCustomRotor(name: name) { _ in nil }]
        }
        let element = view.accessibilityElement(for: node)

        expect(element.accessibilityCustomActions?.map(\.name))
          == ["Its own", "The panel's", "The scene's"]
        expect(element.accessibilityCustomRotors?.map(\.name))
          == ["Its own", "The panel's", "The scene's"]

        for owner in [node, panel, scene] as [SKNode] {
          owner.accessibilityCustomActions = nil
          owner.accessibilityCustomRotors = nil
        }
        expect(element.accessibilityCustomActions).to(beNil())
        expect(element.accessibilityCustomRotors).to(beNil())
        _ = window
      }
      it("asks the nodes around its node until one handles a gesture") {
        let (scene, view, window) = makePresentedScene()
        let outer = GroupNode()
        let inner = GroupNode()
        scene.addChild(outer)
        outer.addChild(inner)
        let art = SKSpriteNode(color: .red, size: CGSize(width: 60, height: 40))
        inner.addChild(art)
        let element = view.accessibilityElement(for: art)

        expect(element.accessibilityPerformEscape()) == false
        expect(inner.received) == ["escape"]
        expect(outer.received) == ["escape"]

        inner.handles = true
        expect(element.accessibilityPerformEscape()) == true
        expect(element.accessibilityPerformMagicTap()) == true
        expect(element.accessibilityScroll(.down)) == true
        expect(inner.received) == ["escape", "escape", "magic tap", "scroll"]
        expect(outer.received) == ["escape"]
        _ = window
      }
      it("covers what a node without a size of its own draws") {
        // SpriteKit reports an empty frame for a bare `SKNode`, at its position:
        // nothing to find under a finger, and nothing for a UI test to tap.
        let (scene, view, window) = makePresentedScene()
        let group = SKNode()
        group.position = CGPoint(x: 160, y: 240)
        group.isAccessibilityElement = true
        let art = SKSpriteNode(color: .red, size: CGSize(width: 100, height: 40))
        art.position.x = 20
        group.addChild(art)
        scene.addChild(group)

        let element = view.accessibilityElement(for: group)

        expectFrame(of: element, near: CGRect(x: 130, y: 220, width: 100, height: 40))
        expect(element.accessibilityActivationPoint.x).to(beCloseTo(180, within: 0.01))
        expect(element.accessibilityActivationPoint.y).to(beCloseTo(240, within: 0.01))
        _ = window
      }
      it("keeps the frame and the point its node was given") {
        // A control reports the area a finger may touch, which is often larger
        // than what it draws.
        let (scene, view, window) = makePresentedScene()
        let node = addControl("Play", to: scene)
        let element = view.accessibilityElement(for: node)

        node.accessibilityActivationPoint = CGPoint(x: 135, y: 225)
        expect(element.accessibilityActivationPoint) == CGPoint(x: 135, y: 225)

        node.accessibilityFrame = CGRect(x: 100, y: 200, width: 120, height: 80)
        expect(element.accessibilityFrame) == CGRect(x: 100, y: 200, width: 120, height: 80)
        expect(element.accessibilityActivationPoint) == CGPoint(x: 135, y: 225)
        _ = window
      }
      it("has no frame before the scene has a size") {
        // Converting through a zero-sized scene divides by it. A frame with NaN
        // in it raises when it reaches a layer.
        let view = AccessibleSKView(frame: .zero)
        let window = UIWindow(frame: .zero)
        window.addSubview(view)
        let scene = SKScene(size: .zero)
        scene.scaleMode = .aspectFit
        view.presentScene(scene)
        let group = SKNode()
        group.isAccessibilityElement = true
        group.addChild(SKSpriteNode(color: .red, size: CGSize(width: 10, height: 10)))
        scene.addChild(group)

        expect(view.accessibilityElement(for: group).accessibilityFrame) == .zero
        _ = window
      }
    } // context("a stand-in")

    context("after a read") {
      it("lets a node go, and its stand-in reports nothing") {
        let (scene, view, window) = makePresentedScene()
        weak var node: SKNode?
        // What iOS does: it keeps every object it was handed.
        var kept = [Any]()
        autoreleasepool {
          node = addControl("Play", to: scene)
          kept = view.accessibilityElements ?? []
          expect(kept).to(haveCount(1))
          scene.removeAllChildren()
        }

        expect(node).to(beNil())
        let element = kept.first as? UIAccessibilityElement
        expect(element).toNot(beNil())
        expect(element?.isAccessibilityElement) == false
        expect(element?.accessibilityLabel).to(beNil())
        expect(element?.accessibilityFrame) == .zero
        expect(element?.accessibilityActivate()) == false
        _ = window
      }
      it("lets a scene go once the next one is presented") {
        let view = AccessibleSKView(frame: CGRect(origin: .zero, size: size))
        let window = UIWindow(frame: CGRect(origin: .zero, size: size))
        window.addSubview(view)
        window.isHidden = false

        weak var first: SKScene?
        var kept = [Any]()
        autoreleasepool {
          // An element itself, so that it is the scene that was read.
          let scene = SKScene(size: size)
          scene.isAccessibilityElement = true
          view.presentScene(scene)
          kept = view.accessibilityElements ?? []
          first = scene
          view.presentScene(SKScene(size: size))
        }

        expect(kept).to(haveCount(1))
        expect(first).to(beNil())
        _ = window
      }
    } // context("after a read")

    context("the element under a finger") {
      // The hit test is public from iOS 18. Below it UIKit takes the first
      // element of the list that contains the point.
      @MainActor
      func hit(_ view: AccessibleSKView, _ x: CGFloat, _ y: CGFloat) -> NSObject? {
        guard #available(iOS 18.0, *) else { return nil }
        return view.accessibilityHitTest(CGPoint(x: x, y: y), event: nil) as? NSObject
      }
      var isTestable: Bool {
        if #available(iOS 18.0, *) { return true } else { return false }
      }

      it("is the one drawn on top, not the first in the list") {
        guard isTestable else { return }
        let (scene, view, window) = makePresentedScene()
        let field = addControl("Field", size: size, to: scene)
        field.zPosition = -1
        addControl("Pause", at: CGPoint(x: 280, y: 440), to: scene)
        expect(labels(in: view).first) == "Field"

        expect(hit(view, 280, 40)?.accessibilityLabel) == "Pause"
        expect(hit(view, 160, 240)?.accessibilityLabel) == "Field"
        _ = window
      }
      it("counts the height of the nodes around it") {
        guard isTestable else { return }
        let (scene, view, window) = makePresentedScene()
        let layer = SKNode()
        layer.zPosition = 10
        scene.addChild(layer)
        addControl("Lifted by its layer", to: layer)
        addControl("On its own", to: scene).zPosition = 5

        expect(hit(view, 160, 240)?.accessibilityLabel) == "Lifted by its layer"
        _ = window
      }
      it("is the later one of two at the same height") {
        guard isTestable else { return }
        let (scene, view, window) = makePresentedScene()
        let earlier = addControl("Earlier", to: scene)
        let later = addControl("Later", to: scene)

        expect(hit(view, 160, 240)?.accessibilityLabel) == "Later"

        // The order in which they are read is not the order they are drawn in.
        scene.accessibilityElements = [later, earlier]
        expect(hit(view, 160, 240)?.accessibilityLabel) == "Later"
        _ = window
      }
      it("is one a node was given, too") {
        guard isTestable else { return }
        let (scene, view, window) = makePresentedScene()
        let board = SKNode()
        scene.addChild(board)
        let square = UIAccessibilityElement(accessibilityContainer: view)
        square.accessibilityLabel = "A1"
        square.accessibilityFrame = CGRect(x: 100, y: 200, width: 40, height: 40)
        board.accessibilityElements = [square]

        expect(hit(view, 110, 210)) === square
        expect(hit(view, 150, 210)).to(beNil())
        _ = window
      }
      it("is under it only within its path, when it has one") {
        guard isTestable else { return }
        let (scene, view, window) = makePresentedScene()
        let round = addControl("Round", size: CGSize(width: 100, height: 100), to: scene)
        round.accessibilityPath = UIBezierPath(ovalIn: CGRect(x: 110, y: 190, width: 100, height: 100))

        expect(hit(view, 160, 240)?.accessibilityLabel) == "Round"
        expect(hit(view, 112, 192)).to(beNil())
        _ = window
      }
      it("is a subview before any node") {
        guard isTestable else { return }
        let (scene, view, window) = makePresentedScene()
        addControl("Field", size: size, to: scene).zPosition = 1000
        let button = OverlayView(frame: CGRect(x: 100, y: 200, width: 120, height: 40))
        button.accessibilityLabel = "Over the scene"
        button.isAccessibilityElement = true
        view.addSubview(button)

        expect(hit(view, 160, 220)?.accessibilityLabel) == "Over the scene"
        expect(hit(view, 160, 100)?.accessibilityLabel) == "Field"
        _ = window
      }
      it("is found where it is drawn when the view is not at the window's corner") {
        guard isTestable else { return }
        let (scene, view, window) = makePresentedScene()
        view.frame = CGRect(x: 40, y: 100, width: 200, height: 200)
        view.layoutIfNeeded()
        addControl("Play", at: CGPoint(x: 100, y: 150), to: scene)

        // The view's own coordinates: 150 up from the bottom edge of 200.
        expect(hit(view, 100, 50)?.accessibilityLabel) == "Play"
        expect(hit(view, 100, 150)).to(beNil())
        _ = window
      }
      it("is nothing where the scene has no element") {
        guard isTestable else { return }
        let (scene, view, window) = makePresentedScene()
        addControl("Play", at: CGPoint(x: 160, y: 400), to: scene)

        expect(hit(view, 160, 400)).to(beNil())
        _ = window
      }
      it("is nothing outside the view") {
        guard isTestable else { return }
        let (scene, view, window) = makePresentedScene()
        view.frame = CGRect(x: 40, y: 100, width: 200, height: 200)
        view.layoutIfNeeded()
        // Its right half lies beyond the view's edge.
        addControl("Half out", at: CGPoint(x: 200, y: 100), to: scene)

        expect(hit(view, 190, 100)?.accessibilityLabel) == "Half out"
        expect(hit(view, 210, 100)).to(beNil())
        _ = window
      }
    } // context("the element under a finger")
  }
}

/// A node that is a control: it has an identifier and records what VoiceOver
/// asks of it.
private final class ControlNode: SKSpriteNode, UIAccessibilityIdentification,
  @preconcurrency AXCustomContentProvider {
  var accessibilityIdentifier: String?
  var accessibilityCustomContent: [AXCustomContent]! = []
  private(set) var received = [String]()

  override func accessibilityActivate() -> Bool {
    received.append("activate")
    return true
  }
  override func accessibilityIncrement() { received.append("increment") }
  override func accessibilityDecrement() { received.append("decrement") }
  override func accessibilityScroll(_ direction: UIAccessibilityScrollDirection) -> Bool {
    received.append("scroll")
    return true
  }
  override func accessibilityPerformEscape() -> Bool {
    received.append("escape")
    return true
  }
  override func accessibilityPerformMagicTap() -> Bool {
    received.append("magic tap")
    return true
  }
  @available(iOS 17.0, *)
  override func accessibilityZoomIn(at point: CGPoint) -> Bool {
    received.append("zoom in")
    return true
  }
  @available(iOS 17.0, *)
  override func accessibilityZoomOut(at point: CGPoint) -> Bool {
    received.append("zoom out")
    return true
  }
  override func accessibilityElementDidBecomeFocused() { received.append("focused") }
  override func accessibilityElementDidLoseFocus() { received.append("unfocused") }
}

/// A node around others that records the gestures it is asked to handle.
private final class GroupNode: SKNode {
  var handles = false
  private(set) var received = [String]()

  override func accessibilityScroll(_ direction: UIAccessibilityScrollDirection) -> Bool {
    received.append("scroll")
    return handles
  }
  override func accessibilityPerformEscape() -> Bool {
    received.append("escape")
    return handles
  }
  override func accessibilityPerformMagicTap() -> Bool {
    received.append("magic tap")
    return handles
  }
}

/// A view that answers a hit test, which UIKit's own views do only with the
/// accessibility runtime loaded.
private final class OverlayView: UIView {
  @available(iOS 18.0, *)
  override func accessibilityHitTest(_ point: CGPoint, event: UIEvent?) -> Any? {
    bounds.contains(point) ? self : nil
  }
}

/// A node whose class has its own answer to what VoiceOver reads.
private final class SpokenNode: SKSpriteNode {
  var spoken: String?

  override var accessibilityLabel: String? {
    get { spoken ?? super.accessibilityLabel }
    set { super.accessibilityLabel = newValue }
  }
  override var accessibilityValue: String? {
    get { spoken ?? super.accessibilityValue }
    set { super.accessibilityValue = newValue }
  }
  override var accessibilityHint: String? {
    get { spoken ?? super.accessibilityHint }
    set { super.accessibilityHint = newValue }
  }
}

/// A node that keeps its contents from readers while it is visible.
private final class ClosedNode: SKNode {
  override var accessibilityElementsHidden: Bool {
    get { true }
    set {}
  }
}
