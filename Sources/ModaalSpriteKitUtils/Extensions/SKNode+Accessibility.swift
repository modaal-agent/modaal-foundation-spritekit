// Copyright (c) 2026 Modaal.dev
// Licensed under the MIT License. See LICENSE file for details.

import SpriteKit
import UIKit

public extension SKNode {

  /// A rect in this node's coordinates, converted to screen coordinates.
  ///
  /// This is what `accessibilityFrame` wants, and getting there is three
  /// conversions rather than one: node → scene, scene → view (which flips the
  /// y axis, since scene coordinates run up and view coordinates run down),
  /// and view → screen.
  ///
  /// Doing it by hand — scaling by some factor and subtracting the height —
  /// is correct only for `.resizeFill` at anchor `(0.5, 0.5)`, and silently
  /// wrong for every other scale mode. `convertPoint(toView:)` knows the scale
  /// mode; the arithmetic does not.
  ///
  /// Returns `nil` when the node is not in a presented scene, since there is
  /// no screen to be in.
  func screenRect(of rect: CGRect) -> CGRect? {
    guard let scene, let view = scene.view else { return nil }

    // Two opposite corners are enough: SpriteKit's node transforms may rotate
    // and scale, but an accessibility frame is axis-aligned regardless, so the
    // bounding box of the converted corners is the honest answer.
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
