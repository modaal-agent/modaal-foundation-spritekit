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

    context("the buttons page") {
      func makeSUT() -> ButtonsScene { ButtonsScene(size: size) }

      it("counts a tap from any of the three buttons") {
        let sut = makeSUT()
        let counter = sut.childNode(withName: "buttons.counter") as? ThemedLabel
        expect(counter?.displayText) == "0 taps"

        button("buttons.states", in: sut)?.action?()
        expect(counter?.displayText) == "1 tap"

        button("buttons.bounds", in: sut)?.action?()
        button("buttons.disabled", in: sut)?.action?()
        expect(counter?.displayText) == "3 taps"
      }

      it("gives the middle button a hit area larger than its artwork") {
        // The point of `touchBounds`: 88 pt of picture, a finger-sized target.
        let sut = makeSUT()
        let wide = button("buttons.bounds", in: sut)
        expect(wide?.size) == CGSize(width: 88, height: 88)
        expect(wide?.touchBounds?.size) == CGSize(width: 140, height: 108)

        // Drawn from the same rect, so the outline cannot drift from the area
        // it illustrates. `SKShapeNode.frame` is the stroke's bounds, so it
        // exceeds the path by the 2 pt line width on each side.
        let outline = sut.childNode(withName: "buttons.boundsOutline") as? SKShapeNode
        expect(outline?.position) == wide?.position
        expect(outline?.frame.size.width).to(beCloseTo(140, within: 4))
        expect(outline?.frame.size.height).to(beCloseTo(108, within: 4))
      }

      it("takes the disabled button out of the accessibility tree") {
        let sut = makeSUT()
        let target = button("buttons.disabled", in: sut)
        expect(target?.isAccessibilityElement) == true

        button("buttons.toggle", in: sut)?.action?()

        expect(target?.isEnabled) == false
        // Stored, not computed — a computed override is never consulted by
        // SpriteKit's accessibility container.
        expect(target?.isAccessibilityElement) == false

        button("buttons.toggle", in: sut)?.action?()
        expect(target?.isAccessibilityElement) == true
      }

      it("draws a different picture once disabled") {
        // `Button` keeps its artwork on a private child sprite, so what the
        // page wired can only be checked by rendering it. That is the
        // stronger check anyway: a disabled texture assigned but never
        // reached would pass an assertion about the assignment.
        let sut = makeSUT()
        guard let enabled = render(scene: sut, size: size) else {
          fail("offscreen render failed")
          return
        }

        button("buttons.toggle", in: sut)?.action?()
        guard let disabled = render(scene: sut, size: size) else {
          fail("offscreen render failed after disabling")
          return
        }

        expect(meanChannelDifference(enabled, disabled)).to(beGreaterThan(1))
      }
    } // context("the buttons page")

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
        // The page's caption claims both paths render identically. This checks
        // it: swapping the mechanism must not change a pixel.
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

      func slider(in scene: SKScene) -> Slider? {
        scene.childNode(withName: "progress.slider") as? Slider
      }

      it("seeds the bar and the slider from one value") {
        let sut = makeSUT()
        expect(slider(in: sut)?.value).to(beCloseTo(0.35))
        expect(bar(in: sut)?.progress).to(beCloseTo(0.35))
      }

      it("drives the bar from the slider") {
        let sut = makeSUT()

        // What a drag and a VoiceOver swipe both reach the bar through.
        slider(in: sut)?.setValue(0.8, notify: true)

        expect(bar(in: sut)?.progress).to(beCloseTo(0.8))
        let readout = sut.childNode(withName: "progress.readout") as? ThemedLabel
        expect(readout?.displayText).to(beginWith("80%"))
      }

      it("moves the slider from the buttons without echoing back") {
        let sut = makeSUT()

        button("progress.increment", in: sut)?.action?()

        // The bar moved once, not twice: a notifying `setValue` here would
        // re-enter `showSliderValue` and set it again.
        expect(slider(in: sut)?.value).to(beCloseTo(0.45))
        expect(bar(in: sut)?.progress).to(beCloseTo(0.45))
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
        // returns, so it reads 100% while the fill is still moving. The
        // lagging mask is pinned in `ProgressBarNodeSpec`; this test covers
        // the page reading the value back.
        let sut = makeSUT()

        button("progress.animate", in: sut)?.action?()

        expect(bar(in: sut)?.progress) == 1
        let readout = sut.childNode(withName: "progress.readout") as? ThemedLabel
        expect(readout?.displayText).to(beginWith("100%"))
      }

      it("narrows both controls rather than overflowing a portrait screen") {
        let sut = makeSUT()
        expect(bar(in: sut)?.size.width) == 480
        expect(slider(in: sut)?.size.width) == 480

        sut.size = CGSize(width: 390, height: 750)

        expect(bar(in: sut)?.size.width) == 342  // 390 less the 48 pt margin
        expect(slider(in: sut)?.size.width) == 342
        expect(bar(in: sut)?.progress).to(beCloseTo(0.35))
        expect(slider(in: sut)?.value).to(beCloseTo(0.35))
      }

      it("builds the slider from the atlas rather than from colours") {
        // The Panels page still builds colour-drawn sliders, so both of
        // `Slider`'s initialisers stay exercised by a screen that runs.
        let sut = makeSUT()

        // The track is composed rather than filled, which is how a rope with
        // a ring at each end survives being stretched to the screen's width.
        expect(slider(in: sut)?.children.contains { $0 is NineSliceNode }) == true
        expect(thumbArt(in: sut)?.texture)
          === GalleryArt.texture(GalleryArt.sliderThumb)
      }

      it("moves the thumb artwork to the end of its travel") {
        // 480 wide less a 44 pt thumb leaves 436 of travel, so full value puts
        // the artwork's centre at +218 rather than at +240.
        let sut = makeSUT()
        expect(thumbArt(in: sut)?.size) == CGSize(width: 44, height: 44)

        slider(in: sut)?.setValue(1)

        expect(thumbArt(in: sut)?.position.x).to(beCloseTo(218))
      }

      /// The slider's thumb sprite, found by the texture the page gave it —
      /// `Slider` keeps its layers private, so there is no name to ask for.
      ///
      /// `@MainActor` because `GalleryArt.texture` is: a local function does
      /// not inherit the isolation an `it` closure has.
      @MainActor
      func thumbArt(in scene: SKScene) -> SKSpriteNode? {
        slider(in: scene)?.children
          .compactMap { $0 as? SKSpriteNode }
          .first { $0.texture === GalleryArt.texture(GalleryArt.sliderThumb) }
      }
    } // context("the progress page")

    context("the checkbox page") {
      func makeSUT() -> CheckboxScene { CheckboxScene(size: size) }

      func box(in scene: SKScene) -> CheckboxNode? {
        scene.childNode(withName: "checkbox.box") as? CheckboxNode
      }

      func readout(in scene: SKScene) -> String? {
        (scene.childNode(withName: "checkbox.readout") as? ThemedLabel)?.displayText
      }

      it("drives the readout from the publisher, not from each call site") {
        let sut = makeSUT()
        expect(readout(in: sut)) == "Sound effects: off"

        box(in: sut)?.setState(.checked, notify: true)

        expect(readout(in: sut)) == "Sound effects: on"
      }

      it("reaches the same readout from the mixed button") {
        // The button, a tap and a VoiceOver activation all arrive as a state
        // change; this is the one that would break first if any of them
        // updated the label directly instead.
        let sut = makeSUT()

        button("checkbox.mixed", in: sut)?.action?()

        expect(box(in: sut)?.state) == .mixed
        expect(readout(in: sut)) == "Sound effects: mixed"
      }

      it("keeps the off artwork for a state the two-state set has no picture for") {
        // `GalleryArt` caches, so this is the same texture object the page
        // handed the control: the value reads "mixed" while the picture stays
        // the off one, which is what the caption says.
        let sut = makeSUT()

        button("checkbox.mixed", in: sut)?.action?()

        expect(box(in: sut)?.texture) === GalleryArt.texture(GalleryArt.checkboxOff)
        expect(box(in: sut)?.accessibilityValue) == "mixed"
      }

      it("toggles enabled, and says so on the button") {
        let sut = makeSUT()

        button("checkbox.enable", in: sut)?.action?()

        expect(box(in: sut)?.isEnabled) == false
        expect(box(in: sut)?.isAccessibilityElement) == false
        expect(button("checkbox.enable", in: sut)?.accessibilityLabel) == "Enable"
      }

      it("gives the 56 pt box an 88 pt target") {
        let sut = makeSUT()
        expect(box(in: sut)?.size) == CGSize(width: 56, height: 56)
        expect(box(in: sut)?.touchBounds?.width) == 88
      }
    } // context("the checkbox page")

    context("the modal page") {
      func makeSUT() -> ModalScene { ModalScene(size: size) }

      /// The alert's parts are nested inside the overlay's panel, so these
      /// search the whole tree rather than the scene's own children.
      func nested(_ name: String, in scene: SKScene) -> SKNode? {
        scene.childNode(withName: "//\(name)")
      }

      it("opens with the alert up, so the reference pins the overlay") {
        let sut = makeSUT()
        let overlay = sut.childNode(withName: "modal.overlay")

        expect(overlay).toNot(beNil())
        expect(nested("modal.panel", in: sut)?.position) == CGPoint.zero
      }

      it("covers the whole scene, chrome included") {
        // A modal that stopped at the safe area would leave the back button
        // live behind it.
        let sut = makeSUT()
        let overlay = sut.childNode(withName: "modal.overlay") as? ModalOverlayNode

        expect(overlay?.coverSize) == size
        expect(overlay?.position) == CGPoint(x: sut.frame.midX, y: sut.frame.midY)
      }

      it("re-covers on rotation") {
        let sut = makeSUT()

        sut.size = CGSize(width: 500, height: 750)

        let overlay = sut.childNode(withName: "modal.overlay") as? ModalOverlayNode
        expect(overlay?.coverSize) == CGSize(width: 500, height: 750)
      }

      it("records the answer and closes on each of the three buttons") {
        for (name, answer) in [
          ("modal.confirm", "Confirmed"), ("modal.cancel", "Cancelled"),
          ("modal.close", "Closed"),
        ] {
          let sut = makeSUT()
          (nested(name, in: sut) as? Button)?.action?()

          let readout = sut.childNode(withName: "modal.readout") as? ThemedLabel
          expect(readout?.displayText).to(equal("You chose: \(answer)"), description: name)
        }
      }

      it("composes the alert rather than shipping one") {
        // The panel is a `NineSliceNode`, a title, a message and three
        // `Button`s put together by the page — the arrangement the docs point
        // at when they say the alert is a recipe.
        let sut = makeSUT()

        expect(nested("modal.background", in: sut)).to(beAKindOf(NineSliceNode.self))
        expect(nested("modal.title", in: sut)).to(beAKindOf(ThemedLabel.self))
        expect(nested("modal.confirm", in: sut)).to(beAKindOf(Button.self))
        expect(nested("modal.close", in: sut)).to(beAKindOf(Button.self))
      }
    } // context("the modal page")

    context("the text input page") {
      func makeSUT() -> TextInputScene { TextInputScene(size: size) }

      func field(in scene: SKScene) -> TextInputNode? {
        scene.childNode(withName: "textinput.field") as? TextInputNode
      }

      it("lays out with no view, which is what a screenshot run has") {
        // The field is a UIKit view held over the scene, and the offscreen
        // renderer has no view hierarchy to add it to. `syncOverlayFrame()`
        // still runs from every layout pass, so a page that broke without a
        // view would fail here rather than in the renderer.
        let sut = makeSUT()
        sut.size = CGSize(width: 500, height: 750)

        expect(field(in: sut)).toNot(beNil())
        expect(field(in: sut)?.text) == ""
      }

      it("backs the field with three slices, not nine") {
        // Zero top and bottom insets drop those rows, which is the degenerate
        // case the node supports and this page is here to show.
        let sut = makeSUT()
        let background = sut.childNode(withName: "textinput.background") as? NineSliceNode

        expect(background?.children.count) == 3
        expect(background?.minimumSize.height) == 0
      }

      it("keeps the field and its background on the same centre") {
        let sut = makeSUT()

        sut.size = CGSize(width: 500, height: 750)

        let background = sut.childNode(withName: "textinput.background")
        expect(field(in: sut)?.position) == background?.position
      }

      it("shows what was typed") {
        let sut = makeSUT()
        let readout = sut.childNode(withName: "textinput.readout") as? ThemedLabel
        expect(readout?.displayText).to(beginWith("textPublisher"))
      }
    } // context("the text input page")

    context("the labels page") {
      func makeSUT() -> LabelsScene { LabelsScene(size: size) }

      func label(_ name: String, in scene: SKScene) -> ThemedLabel? {
        scene.childNode(withName: name) as? ThemedLabel
      }

      it("cuts the heading out of the wood tile") {
        let sut = makeSUT()
        let heading = sut.childNode(withName: "labels.heading") as? TextureFilledLabelNode

        expect(heading?.text) == "LEVEL ONE"
        expect(heading?.isAccessibilityElement) == true
        expect(heading?.accessibilityLabel) == "LEVEL ONE"
      }

      it("re-cuts the fill when the heading changes") {
        let sut = makeSUT()
        let heading = sut.childNode(withName: "labels.heading") as? TextureFilledLabelNode
        let before = heading?.calculateAccumulatedFrame().width

        button("labels.retext", in: sut)?.action?()

        expect(heading?.text) == "LEVEL TWO"
        expect(heading?.calculateAccumulatedFrame().width).toNot(equal(before))
      }

      it("wraps within the width, and truncates under a line limit") {
        // The truncated label must be shorter than the wrapped one, which is
        // only true if the sentence needs more than two lines at this width.
        // At a width the sentence already fits, a line limit leaves both
        // labels the same size.
        let sut = makeSUT()
        let wrapped = label("labels.wrapped", in: sut)
        let truncated = label("labels.truncated", in: sut)

        let wrappedHeight = wrapped?.calculateAccumulatedFrame().height ?? 0
        expect(wrapped?.calculateAccumulatedFrame().width).to(beLessThanOrEqualTo(220))
        expect(truncated?.calculateAccumulatedFrame().width).to(beLessThanOrEqualTo(220))
        // Three rendered lines against the wrapped label's four. This
        // comparison also pins the wrap width: at a width the filler already
        // fits within the line limit, both labels are the same height and the
        // screen stops showing the limit taking effect.
        expect(truncated?.calculateAccumulatedFrame().height)
          .to(beLessThan(wrappedHeight))
      }

      it("shows the one-line case running past the width, because it does") {
        // SpriteKit ignores `preferredMaxLayoutWidth` at `numberOfLines = 1`.
        // The page draws that rather than hiding it, and this is what would
        // fail if a future OS started clamping.
        let sut = makeSUT()
        let unbroken = label("labels.unbroken", in: sut)

        expect(unbroken?.calculateAccumulatedFrame().width).to(beGreaterThan(220))
      }
    } // context("the labels page")
  }
}
