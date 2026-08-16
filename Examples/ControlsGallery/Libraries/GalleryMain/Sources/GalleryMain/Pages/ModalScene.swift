// Copyright (c) 2026 Modaal.dev
// Licensed under the MIT License. See LICENSE file for details.

import ModaalSpriteKitSupport
import SpriteKit
import UIKit

/// `ModalOverlayNode` with an alert composed on top of it.
///
/// `ModalOverlayNode` ships the barrier, the dimmer and the slide. The alert
/// inside the panel — the `NineSliceNode` background, the title, the two
/// `Button`s and the close glyph in the corner — is composed by `makeAlert()`
/// below, in about thirty lines. Those thirty lines are the styling decisions
/// specific to one game, which is why the node takes a panel rather than a
/// title and a list of button captions.
///
/// The page opens with the alert already up. Any of the three buttons closes
/// it, as does a tap on the dimmed background: `dismissesOnBackgroundTap` is on
/// here to demonstrate it, and off by default on the node, so a confirmation
/// the player has to answer is not dismissed by a stray tap.
///
/// The sounds are played here, by the page: the panel's slide gets a `whoosh`
/// in both directions, and the button that commits gets a `confirm` on top of
/// it. `ModalOverlayNode` plays nothing itself — which two of these three
/// buttons deserve a sound is a decision about this screen.
final class ModalScene: DemoScene {

  private static let panelSize = CGSize(width: 380, height: 210)
  private static let panelCapInsets = UIEdgeInsets(top: 20, left: 20, bottom: 20, right: 20)
  private static let closeButtonSize = CGSize(width: 40, height: 40)

  private let overlay: ModalOverlayNode
  private let showButton: Button
  private let readout: ThemedLabel
  private let caption: ThemedLabel

  init(size: CGSize) {
    let alert = Self.makeAlert()
    overlay = ModalOverlayNode(
      coverSize: size,
      panel: alert.panel,
      panelSize: Self.panelSize,
      dismissesOnBackgroundTap: true)
    overlay.name = "modal.overlay"

    showButton = makeGalleryButton(
      title: "Show alert", name: "modal.show", identifier: "gallery.modal.show")

    readout = ThemedLabel(
      "", font: .systemFont(ofSize: 17, weight: .medium), color: .white)
    readout.name = "modal.readout"
    readout.verticalAlignmentMode = .center

    caption = ThemedLabel(
      "Tap the dimmed area to dismiss — that behaviour is opt-in.",
      font: .systemFont(ofSize: 14), color: SKColor(white: 1, alpha: 0.85))
    caption.name = "modal.caption"
    caption.verticalAlignmentMode = .center

    super.init(size: size, title: "Modal", identifier: "modal")

    showButton.action = { [weak self] in self?.present() }
    // Only the committing button gets the second sound; "Stay" and the close
    // glyph are ways out, and a way out that congratulates itself is noise.
    alert.confirm.action = { [weak self] in self?.answer("Confirmed", sound: .confirm) }
    alert.cancel.action = { [weak self] in self?.answer("Cancelled") }
    alert.close.action = { [weak self] in self?.answer("Closed") }
  }

  override func buildContent() {
    addChild(showButton)
    addChild(readout)
    addChild(caption)

    // Presented from the start, un-animated, so this page's screenshot
    // reference covers the overlay rather than the button that opens it.
    overlay.present(in: self, animated: false)
  }

  override func layoutContent(_ metrics: SceneMetrics) {
    let area = contentArea(metrics)

    showButton.position = CGPoint(x: area.midX, y: area.midY + 20)
    readout.position = CGPoint(x: area.midX, y: area.midY - 30)
    caption.position = CGPoint(x: area.midX, y: area.midY - 70)

    // The cover is the whole scene, chrome included: a cover stopping at the
    // safe area would leave this page's back button live behind the modal.
    overlay.coverSize = size
    overlay.position = CGPoint(x: frame.midX, y: frame.midY)
  }

  // MARK: - Private

  private func present() {
    readout.displayText = ""
    overlay.present(in: self)
    GalleryAudio.play(.whoosh)
  }

  private func answer(_ choice: String, sound: GallerySound? = nil) {
    readout.displayText = "You chose: \(choice)"
    overlay.dismiss()
    GalleryAudio.play(.whoosh)
    if let sound {
      GalleryAudio.play(sound)
    }
  }

  /// The alert recipe: a nine-sliced panel, a title, two buttons and a close
  /// glyph, all centred on the panel's own origin so the overlay's slide
  /// carries them together.
  private static func makeAlert()
    -> (panel: SKNode, confirm: Button, cancel: Button, close: Button) {
      let panel = SKNode()
      panel.name = "modal.panel"

      let background = NineSliceNode(
        texture: GalleryArt.texture(GalleryArt.panel),
        capInsets: panelCapInsets,
        size: panelSize)
      background.name = "modal.background"
      panel.addChild(background)

      let title = ThemedLabel(
        "Leave the level?", font: .systemFont(ofSize: 20, weight: .semibold),
        color: SKColor(red: 0.24, green: 0.15, blue: 0.08, alpha: 1))
      title.name = "modal.title"
      title.verticalAlignmentMode = .center
      title.position = CGPoint(x: 0, y: 46)
      panel.addChild(title)

      let message = ThemedLabel(
        "Your progress is saved.", font: .systemFont(ofSize: 15),
        color: SKColor(red: 0.32, green: 0.22, blue: 0.12, alpha: 1))
      message.name = "modal.message"
      message.verticalAlignmentMode = .center
      message.position = CGPoint(x: 0, y: 14)
      panel.addChild(message)

      let confirm = makeGalleryButton(
        title: "Leave", name: "modal.confirm", identifier: "gallery.modal.confirm",
        size: CGSize(width: 120, height: 42))
      confirm.position = CGPoint(x: -68, y: -46)
      panel.addChild(confirm)

      let cancel = makeGalleryButton(
        title: "Stay", name: "modal.cancel", identifier: "gallery.modal.cancel",
        size: CGSize(width: 120, height: 42))
      cancel.position = CGPoint(x: 68, y: -46)
      panel.addChild(cancel)

      let close = Button(
        texture: GalleryArt.texture(GalleryArt.buttonClose), size: closeButtonSize)
      close.name = "modal.close"
      close.accessibilityLabel = "Close"
      close.accessibilityIdentifier = "gallery.modal.close"
      close.setTexture(
        GalleryArt.texture(GalleryArt.buttonClosePressed), forState: .highlighted)
      close.position = CGPoint(
        x: panelSize.width / 2 - 26, y: panelSize.height / 2 - 24)
      panel.addChild(close)

      return (panel, confirm, cancel, close)
    }
}
