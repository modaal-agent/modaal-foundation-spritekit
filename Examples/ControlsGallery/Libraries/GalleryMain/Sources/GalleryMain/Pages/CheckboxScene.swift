// Copyright (c) 2026 Modaal.dev
// Licensed under the MIT License. See LICENSE file for details.

import Combine
import ModaalSpriteKitSupport
import SpriteKit
import UIKit

/// `CheckboxNode` with its state published to a label.
///
/// The control here is two-state: the art set has an on and an off picture and
/// no third one, which is the common case. "Set mixed" shows what a two-state
/// control does with a state it has no picture for — it keeps the unchecked
/// artwork and still reports `mixed` to VoiceOver, since the checked picture
/// would contradict that value.
///
/// The label is driven by `statePublisher` rather than updated at each call
/// site, so a tap, the "Set mixed" button and a VoiceOver activation all reach
/// it by the same path.
final class CheckboxScene: DemoScene {

  private static let boxSize = CGSize(width: 56, height: 56)
  /// The artwork is 56 pt; `touchBounds` widens the hit area to this.
  private static let touchTarget = CGSize(width: 88, height: 88)

  private let box: CheckboxNode
  private let readout: ThemedLabel
  private let mixedButton: Button
  private let enableButton: Button
  private let caption: ThemedLabel

  init(size: CGSize) {
    box = CheckboxNode(
      uncheckedTexture: GalleryArt.texture(GalleryArt.checkboxOff),
      checkedTexture: GalleryArt.texture(GalleryArt.checkboxOn),
      size: Self.boxSize)
    box.name = "checkbox.box"
    box.accessibilityLabel = "Sound effects"
    box.accessibilityIdentifier = "gallery.checkbox.box"
    box.touchBounds = CGRect(
      x: -Self.touchTarget.width / 2, y: -Self.touchTarget.height / 2,
      width: Self.touchTarget.width, height: Self.touchTarget.height)

    readout = ThemedLabel(
      "", font: .systemFont(ofSize: 17, weight: .medium), color: .white)
    readout.name = "checkbox.readout"
    readout.verticalAlignmentMode = .center

    mixedButton = makeGalleryButton(
      title: "Set mixed", name: "checkbox.mixed",
      identifier: "gallery.checkbox.mixed")
    enableButton = makeGalleryButton(
      title: "Disable", name: "checkbox.enable",
      identifier: "gallery.checkbox.enable")

    caption = ThemedLabel(
      "", font: .systemFont(ofSize: 14), color: SKColor(white: 1, alpha: 0.85))
    caption.name = "checkbox.caption"
    caption.verticalAlignmentMode = .center

    super.init(size: size, title: "Checkbox", identifier: "checkbox")

    // One path to the label: a tap, this button and a VoiceOver activation all
    // arrive as a state change rather than as three separate updates.
    box.statePublisher
      .sink { [weak self] state in self?.show(state) }
      .store(in: &cancellables)

    mixedButton.action = { [weak self] in self?.box.setState(.mixed, notify: true) }
    enableButton.action = { [weak self] in self?.toggleEnabled() }
  }

  override func buildContent() {
    addChild(box)
    addChild(readout)
    addChild(mixedButton)
    addChild(enableButton)
    addChild(caption)
    updateCaption()
  }

  override func layoutContent(_ metrics: SceneMetrics) {
    let area = contentArea(metrics)

    box.position = CGPoint(x: area.midX - 90, y: area.midY + 40)
    readout.position = CGPoint(x: area.midX + 40, y: box.position.y)

    let row = area.midY - 60
    mixedButton.position = CGPoint(x: area.midX - 74, y: row)
    enableButton.position = CGPoint(x: area.midX + 74, y: row)

    caption.position = CGPoint(x: area.midX, y: row - 46)
  }

  // MARK: - Private

  private var cancellables = Set<AnyCancellable>()

  private func show(_ state: CheckboxNode.CheckState) {
    switch state {
    case .unchecked:
      readout.displayText = "Sound effects: off"
    case .checked:
      readout.displayText = "Sound effects: on"
    case .mixed:
      readout.displayText = "Sound effects: mixed"
    }
    updateCaption()
  }

  private func toggleEnabled() {
    box.isEnabled.toggle()
    setGalleryButtonTitle(box.isEnabled ? "Disable" : "Enable", on: enableButton)
    updateCaption()
  }

  private func updateCaption() {
    guard box.isEnabled else {
      caption.displayText = "Disabled: dimmed, and out of the accessibility tree."
      return
    }
    caption.displayText = box.state == .mixed
      ? "No mixed artwork in this set, so it keeps the off picture and says “mixed”."
      : "VoiceOver reads “\(box.accessibilityValue ?? "")”. Tap anywhere in 88 pt."
  }
}
