// Copyright (c) 2026 Modaal.dev
// Licensed under the MIT License. See LICENSE file for details.

import Combine
import ModaalSpriteKitSupport
import SpriteKit
import UIKit

/// `TextInputNode` over a `NineSliceNode` field background.
///
/// The field is a real `UITextField` held over the scene, so the keyboard,
/// selection, autocorrect and VoiceOver come from UIKit. `TextInputNode` draws
/// nothing itself, so the chrome behind it is a separate node.
///
/// That background is the same `NineSliceNode` the Panels screen uses, with its
/// top and bottom insets set to zero: those slices drop out and the node
/// becomes the three-slice horizontal stretch a single-line field needs.
///
/// `keyboardWillChangeFrame(_:)` below is the keyboard avoidance the node
/// leaves to its caller, written the way the docs describe: observe the
/// notification, read the end frame, move the content this page knows about.
final class TextInputScene: DemoScene {

  private static let fieldSize = CGSize(width: 320, height: 44)
  private static let backgroundInsets = UIEdgeInsets(top: 0, left: 24, bottom: 0, right: 24)
  /// How far the field sits above the content's centre when the keyboard is up.
  private static let keyboardLift: CGFloat = 90

  private let background: NineSliceNode
  private let field: TextInputNode
  private let readout: ThemedLabel
  private let doneButton: Button
  private let caption: ThemedLabel

  init(size: CGSize) {
    background = NineSliceNode(
      texture: GalleryArt.texture(GalleryArt.panel),
      capInsets: Self.backgroundInsets,
      size: CGSize(width: Self.fieldSize.width + 16, height: Self.fieldSize.height + 12))
    background.name = "textinput.background"

    field = TextInputNode(
      size: Self.fieldSize,
      style: TextInputNode.Style(
        font: .systemFont(ofSize: 17),
        textColor: SKColor(red: 0.24, green: 0.15, blue: 0.08, alpha: 1),
        tintColor: SKColor(red: 0.42, green: 0.62, blue: 0.95, alpha: 1),
        placeholderColor: SKColor(red: 0.45, green: 0.36, blue: 0.26, alpha: 1),
        textInset: 10,
        returnKeyType: .done),
      placeholder: "Player name")
    field.name = "textinput.field"
    field.accessibilityIdentifier = "gallery.textinput.field"
    field.accessibilityLabel = "Player name"

    readout = ThemedLabel(
      "", font: .systemFont(ofSize: 15), color: SKColor(white: 1, alpha: 0.85))
    readout.name = "textinput.readout"
    readout.verticalAlignmentMode = .center

    doneButton = makeGalleryButton(
      title: "Done", name: "textinput.done", identifier: "gallery.textinput.done")

    caption = ThemedLabel(
      "A UITextField over the scene: three slices behind it, no sprite caret.",
      font: .systemFont(ofSize: 14), color: SKColor(white: 1, alpha: 0.7))
    caption.name = "textinput.caption"
    caption.verticalAlignmentMode = .center

    super.init(size: size, title: "Text input", identifier: "textinput")

    field.textPublisher
      .sink { [weak self] text in self?.show(text) }
      .store(in: &cancellables)
    doneButton.action = { [weak self] in self?.field.endEditing() }

    NotificationCenter.default.addObserver(
      self,
      selector: #selector(keyboardWillChangeFrame(_:)),
      name: UIResponder.keyboardWillChangeFrameNotification,
      object: nil)
  }

  deinit {
    NotificationCenter.default.removeObserver(self)
  }

  /// The overlay is a subview of the `SKView`, so presenting Home over this
  /// page leaves the field on top of it, still taking touches, unless the page
  /// detaches it here. SpriteKit reports the scene swap to the scene, not to
  /// the node, which is why `TextInputNode` documents this call site.
  override func willMove(from view: SKView) {
    super.willMove(from: view)
    field.detachOverlay()
  }

  override func buildContent() {
    addChild(background)
    addChild(field)
    addChild(readout)
    addChild(doneButton)
    addChild(caption)
    show(field.text)
  }

  override func layoutContent(_ metrics: SceneMetrics) {
    let area = contentArea(metrics)
    let centre = CGPoint(x: area.midX, y: area.midY + 30 + keyboardOffset)

    background.position = centre
    field.position = centre
    readout.position = CGPoint(x: area.midX, y: centre.y - 46)
    doneButton.position = CGPoint(x: area.midX, y: centre.y - 92)
    caption.position = CGPoint(x: area.midX, y: area.minY + 30)

    // The overlay's frame comes from the node's position, and nothing watches
    // for it: this is the documented call site.
    field.syncOverlayFrame()
  }

  // MARK: - Private

  private var cancellables = Set<AnyCancellable>()
  private var keyboardOffset: CGFloat = 0

  private func show(_ text: String) {
    readout.displayText = text.isEmpty
      ? "textPublisher emits on every keystroke."
      : "Typed: \(text)"
  }

  /// The keyboard avoidance the node leaves to its caller: this page knows
  /// which nodes may move and by how much, and moves them.
  @objc private func keyboardWillChangeFrame(_ notification: Notification) {
    guard
      let end = notification.userInfo?[UIResponder.keyboardFrameEndUserInfoKey]
        as? CGRect,
      let view = view
    else { return }

    let covered = end.minY < view.bounds.maxY
    keyboardOffset = covered ? Self.keyboardLift : 0
    layoutContent(SceneMetrics(scene: self))
  }
}
