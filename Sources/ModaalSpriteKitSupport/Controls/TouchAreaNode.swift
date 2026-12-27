// Copyright (c) 2026 Modaal.dev
// Licensed under the MIT License. See LICENSE file for details.

import SpriteKit

/// Brings a control the touches inside its `touchBounds` that land beside its
/// artwork.
///
/// SpriteKit finds the node on top under a touch by the nodes' own frames and
/// hands the touch to that node, or to the nearest one around it that takes
/// touches. It does not ask a control for its area, nor through `contains(_:)`.
/// This clear sprite covers the area from inside the control, so SpriteKit finds
/// it there and hands the touch on to the control.
final class TouchAreaNode: SKSpriteNode {

  init() {
    super.init(texture: nil, color: .clear, size: .zero)
  }

  @available(*, unavailable)
  required init?(coder aDecoder: NSCoder) {
    fatalError("init(coder:) has not been implemented")
  }

  /// Covers `bounds`, given in `control`'s own coordinates. `nil` leaves the
  /// control with its own frame.
  func cover(_ bounds: CGRect?, of control: SKNode) {
    guard let bounds else {
      removeFromParent()
      return
    }

    size = CGSize(width: bounds.width, height: bounds.height)
    position = CGPoint(x: bounds.midX, y: bounds.midY)
    if parent !== control {
      control.insertChild(self, at: 0)
    }
  }
}
