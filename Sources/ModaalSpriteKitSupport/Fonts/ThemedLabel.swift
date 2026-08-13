// Copyright (c) 2026 Modaal.dev
// Licensed under the MIT License. See LICENSE file for details.

import CoreGraphics
import Foundation
import SpriteKit
import UIKit

/// A label that actually renders in the font it was given.
///
/// The obvious spelling — `SKLabelNode(fontNamed: font.fontName)` — is a trap.
/// `fontNamed:` takes a *PostScript* name, and when it cannot resolve one it
/// falls back to Times New Roman without saying anything. A family name like
/// `"SF Pro Text"` is not a PostScript name, and the system font's real name
/// is private (`".SFUI-Regular"`), which Core Text will not look up either.
/// The result is a screen of serif text next to correctly-rendered chrome, and
/// no error anywhere.
///
/// Setting `attributedText` with a real `UIFont` skips name resolution
/// entirely, so any font the caller can resolve — including the system font —
/// renders correctly. The cost is that `text`, `fontSize` and `fontColor` no
/// longer drive the label, which is why this class owns `displayText`,
/// `pointSize` and `displayColor` instead.
public final class ThemedLabel: SKLabelNode {

  /// The label's text. Assigning re-renders.
  public var displayText: String {
    didSet {
      guard displayText != oldValue else { return }
      render()
    }
  }

  /// The label's size in points. Assigning re-renders.
  ///
  /// The font passed at init supplies the default; assign only for display
  /// type whose size deliberately tracks the scene. UI type keeps the theme's
  /// point size.
  public var pointSize: CGFloat {
    didSet {
      guard pointSize != oldValue else { return }
      render()
    }
  }

  /// The label's colour. Assigning re-renders.
  ///
  /// `SKLabelNode.fontColor` is inert on this class for the same reason
  /// `text` and `fontSize` are: the label is drawn from `attributedText`, and
  /// the colour lives in the attributes. Assigning `fontColor` on a
  /// `ThemedLabel` silently does nothing, so the property is spelled here.
  public var displayColor: UIColor {
    didSet {
      guard displayColor != oldValue else { return }
      render()
    }
  }

  public init(_ text: String = "", font: UIFont, color: UIColor) {
    self.baseFont = font
    self.displayColor = color
    self.displayText = text
    self.pointSize = font.pointSize

    super.init()

    horizontalAlignmentMode = .center
    verticalAlignmentMode = .center
    render()
  }

  @available(*, unavailable)
  public required init?(coder aDecoder: NSCoder) {
    fatalError("init(coder:) has not been implemented")
  }

  // MARK: - Private

  private let baseFont: UIFont

  private func render() {
    attributedText = NSAttributedString(
      string: displayText,
      attributes: [
        .font: baseFont.withSize(pointSize),
        .foregroundColor: displayColor,
      ])
  }
}
