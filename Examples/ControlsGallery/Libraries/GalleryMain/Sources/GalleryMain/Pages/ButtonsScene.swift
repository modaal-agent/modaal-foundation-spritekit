// Copyright (c) 2026 Modaal.dev
// Licensed under the MIT License. See LICENSE file for details.

import Combine
import ModaalSpriteKitSupport
import SpriteKit
import UIKit

/// `Button`'s three states and its hit area, with a sound on each press.
///
/// Three buttons, each showing one thing the type does that a
/// `touchesEnded`-only implementation does not:
///
/// - **States.** The first swaps to a pressed texture and scales while held.
///   Drag off it and it un-highlights; drag back and it highlights again; only
///   lifting inside fires the action.
/// - **A hit area independent of the artwork.** The second is the same 88 pt
///   picture with `touchBounds` widened to 140×108, drawn as an outline so the
///   difference is visible. Small artwork gets a finger-sized target without a
///   transparent border in the asset.
/// - **Disabled.** The third carries a disabled texture and a toggle. While
///   disabled it takes no touches and leaves the accessibility tree, so
///   VoiceOver stops offering it.
///
/// The sound is played from the button's `action` closure, not by the control:
/// no shipped control takes a sound service. `GallerySound` is where the
/// gallery keeps that wiring.
final class ButtonsScene: DemoScene {

  /// The artwork is 96×88; drawn at 88 pt square it sits on the 44 pt minimum
  /// twice over, which is what leaves the widened bounds below something to
  /// demonstrate rather than something to fix.
  private static let buttonSize = CGSize(width: 88, height: 88)

  /// The second button's hit area — wider and taller than its picture.
  private static let wideTouchBounds = CGSize(width: 140, height: 108)

  private let statesButton: Button
  private let boundsButton: Button
  private let boundsOutline: SKShapeNode
  private let disabledButton: Button
  private let toggleButton: Button
  private let tapCounter: ThemedLabel
  private let caption: ThemedLabel

  private var taps = 0

  init(size: CGSize) {
    statesButton = Button(texture: GalleryArt.texture(GalleryArt.buttonPrimary),
      size: Self.buttonSize)
    statesButton.name = "buttons.states"
    statesButton.accessibilityLabel = "Menu"
    statesButton.accessibilityIdentifier = "gallery.buttons.states"
    statesButton.setTexture(
      GalleryArt.texture(GalleryArt.buttonPrimaryPressed), forState: .highlighted)
    statesButton.resizeMode = .onHighlight(scale: 0.94)
    statesButton.animationDuration = 0.08

    boundsButton = Button(texture: GalleryArt.texture(GalleryArt.buttonPrimary),
      size: Self.buttonSize)
    boundsButton.name = "buttons.bounds"
    boundsButton.accessibilityLabel = "Wide target"
    boundsButton.accessibilityIdentifier = "gallery.buttons.bounds"
    boundsButton.setTexture(
      GalleryArt.texture(GalleryArt.buttonPrimaryPressed), forState: .highlighted)
    boundsButton.touchBounds = CGRect(
      x: -Self.wideTouchBounds.width / 2, y: -Self.wideTouchBounds.height / 2,
      width: Self.wideTouchBounds.width, height: Self.wideTouchBounds.height)

    // Drawn from the same rect the button is given, so the outline cannot
    // drift from the hit area it is illustrating.
    boundsOutline = SKShapeNode(
      rect: boundsButton.touchBounds ?? .zero, cornerRadius: 8)
    boundsOutline.name = "buttons.boundsOutline"
    boundsOutline.strokeColor = SKColor(red: 0.45, green: 0.85, blue: 0.55, alpha: 0.9)
    boundsOutline.lineWidth = 2
    boundsOutline.fillColor = .clear

    disabledButton = Button(texture: GalleryArt.texture(GalleryArt.buttonPrimary),
      size: Self.buttonSize)
    disabledButton.name = "buttons.disabled"
    disabledButton.accessibilityLabel = "Save"
    disabledButton.accessibilityIdentifier = "gallery.buttons.disabled"
    disabledButton.setTexture(
      GalleryArt.texture(GalleryArt.buttonDisabled), forState: .disabled)

    toggleButton = makeGalleryButton(
      title: "Disable", name: "buttons.toggle",
      identifier: "gallery.buttons.toggle", size: CGSize(width: 108, height: 40))

    tapCounter = ThemedLabel(
      "", font: .systemFont(ofSize: 17, weight: .medium), color: .white)
    tapCounter.name = "buttons.counter"
    tapCounter.verticalAlignmentMode = .center

    caption = ThemedLabel(
      "", font: .systemFont(ofSize: 14), color: SKColor(white: 1, alpha: 0.85))
    caption.name = "buttons.caption"
    caption.verticalAlignmentMode = .center

    super.init(size: size, title: "Buttons", identifier: "buttons")

    statesButton.action = { [weak self] in self?.countTap() }
    boundsButton.action = { [weak self] in self?.countTap() }
    disabledButton.action = { [weak self] in self?.countTap() }
    toggleButton.action = { [weak self] in self?.toggleDisabled() }
  }

  override func buildContent() {
    addChild(statesButton)
    // Behind the button rather than inside it. A touch on a node inside a
    // button is the button's, so an outline there would widen the hit area by
    // itself and show nothing about `touchBounds`.
    addChild(boundsOutline)
    addChild(boundsButton)
    addChild(disabledButton)
    addChild(toggleButton)
    addChild(tapCounter)
    addChild(caption)
    updateCounter()
    updateCaption()
  }

  override func layoutContent(_ metrics: SceneMetrics) {
    let area = contentArea(metrics)

    let row = area.midY + 40
    statesButton.position = CGPoint(x: area.midX - 130, y: row)
    boundsButton.position = CGPoint(x: area.midX, y: row)
    boundsOutline.position = boundsButton.position
    disabledButton.position = CGPoint(x: area.midX + 130, y: row)

    tapCounter.position = CGPoint(x: area.midX, y: row - 96)
    toggleButton.position = CGPoint(x: area.midX, y: row - 140)
    caption.position = CGPoint(x: area.midX, y: row - 186)
  }

  // MARK: - Private

  private func countTap() {
    taps += 1
    // The control is silent; the page decides that a press makes a sound.
    GalleryAudio.play(.tap)
    updateCounter()
  }

  private func toggleDisabled() {
    disabledButton.isEnabled.toggle()
    setGalleryButtonTitle(
      disabledButton.isEnabled ? "Disable" : "Enable", on: toggleButton)
    updateCaption()
  }

  private func updateCounter() {
    tapCounter.displayText = taps == 1 ? "1 tap" : "\(taps) taps"
  }

  private func updateCaption() {
    caption.displayText = disabledButton.isEnabled
      ? "Middle button: 88 pt of art, 140×108 of hit area."
      : "Disabled: its own texture, no touches, out of the accessibility tree."
  }
}
