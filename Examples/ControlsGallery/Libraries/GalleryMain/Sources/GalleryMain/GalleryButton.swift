// Copyright (c) 2026 Modaal.dev
// Licensed under the MIT License. See LICENSE file for details.

import ModaalSpriteKitSupport
import SpriteKit
import UIKit

/// A labelled `Button` in the gallery's own style.
///
/// The action is left unset: a page assigns it after `super.init`, so the
/// closure can capture the scene weakly. Assigning it here would mean handing
/// this function a closure that already holds the scene, which is the cycle the
/// page is avoiding.
///
/// `accessibilityIdentifier` follows the gallery's `gallery.<screen>.<element>`
/// convention, so every button in the app has a stable handle for UI
/// automation without each page inventing one.
@MainActor
func makeGalleryButton(
  title: String,
  name: String,
  identifier: String,
  size: CGSize = CGSize(width: 132, height: 40)) -> Button {
    let button = Button(texture: nil, size: size)
    button.name = name
    button.color = SKColor(red: 0.22, green: 0.32, blue: 0.55, alpha: 1)
    button.accessibilityLabel = title
    button.accessibilityIdentifier = identifier

    let label = ThemedLabel(
      title, font: .systemFont(ofSize: 15, weight: .medium), color: .white)
    label.name = "\(name).label"
    label.verticalAlignmentMode = .center
    button.addChild(label)
    return button
  }

/// Change a gallery button's caption in place.
///
/// The label is a child rather than a property of `Button`, so a page that
/// toggles a caption goes through here instead of rebuilding the button and
/// losing its action.
@MainActor
func setGalleryButtonTitle(_ title: String, on button: Button) {
  guard let label = button.childNode(withName: "\(button.name ?? "").label") as? ThemedLabel
  else { return }
  label.displayText = title
  button.accessibilityLabel = title
}
