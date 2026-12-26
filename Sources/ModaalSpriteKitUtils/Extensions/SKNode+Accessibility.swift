// Copyright (c) 2026 Modaal.dev
// Licensed under the MIT License. See LICENSE file for details.

import SpriteKit
import UIKit

public extension SKNode {

  /// The element an `AccessibleSKView` lists for this node. `nil` while the node
  /// is in no scene that such a view presents.
  ///
  /// iOS knows this element, not the node, so use it wherever iOS takes or gives
  /// one: as the argument of a notification, as the target of a custom rotor's
  /// result, to compare with `UIAccessibility.focusedElement(using:)`, and to ask
  /// for `accessibilityElementIsFocused()`.
  ///
  /// ```swift
  /// UIAccessibility.post(
  ///   notification: .layoutChanged,
  ///   argument: retryButton.accessibilityStandIn)
  /// ```
  var accessibilityStandIn: UIAccessibilityElement? {
    (scene?.view as? AccessibleSKView)?.accessibilityElement(for: self)
  }

  /// A rect in this node's coordinates, converted to screen coordinates.
  ///
  /// This is what `accessibilityFrame` wants, and getting there is three
  /// conversions rather than one: node → scene, scene → view (which flips the
  /// y axis, since scene coordinates run up and view coordinates run down),
  /// and view → screen.
  ///
  /// The hand-written version — scaling by some factor and subtracting the
  /// height — is correct only for `.resizeFill` at anchor `(0.5, 0.5)`, and
  /// wrong for every other scale mode, with no error to say so. The
  /// scene-to-view step goes through `convertPoint(toView:)`, which applies
  /// the scale mode.
  ///
  /// Returns `nil` when the node is not in a presented scene, since there is
  /// no screen to be in.
  func screenRect(of rect: CGRect) -> CGRect? {
    guard let scene, let view = scene.view else { return nil }

    // Two opposite corners are enough. A node transform may rotate and scale,
    // but an accessibility frame is axis-aligned either way, so the result is
    // the bounding box of the converted corners.
    let sceneMin = convert(CGPoint(x: rect.minX, y: rect.minY), to: scene)
    let sceneMax = convert(CGPoint(x: rect.maxX, y: rect.maxY), to: scene)

    let viewMin = scene.convertPoint(toView: sceneMin)
    let viewMax = scene.convertPoint(toView: sceneMax)

    let viewRect = CGRect(
      x: min(viewMin.x, viewMax.x),
      y: min(viewMin.y, viewMax.y),
      width: abs(viewMax.x - viewMin.x),
      height: abs(viewMax.y - viewMin.y))

    return view.convert(viewRect, to: nil)
  }
}
