// Copyright (c) 2026 Modaal.dev
// Licensed under the MIT License. See LICENSE file for details.

import SpriteKit

public extension SKAction {
  /// A copy of the action with the given timing mode applied.
  ///
  /// `timingMode` is a mutable property on a reference type, so setting it on
  /// a shared action would retime every other use of that same instance.
  /// Returning a copy also lets the timing be applied inline, inside the
  /// `sequence` that uses it:
  ///
  /// ```swift
  /// node.run(.sequence([
  ///   .move(to: target, duration: 0.3).withTimingMode(.easeOut),
  ///   .fadeOut(withDuration: 0.2)
  /// ]))
  /// ```
  func withTimingMode(_ mode: SKActionTimingMode) -> SKAction {
    guard let action = copy() as? SKAction else { return self }
    action.timingMode = mode
    return action
  }

  /// A copy of the action driven by a custom timing curve.
  ///
  /// Pair with `SpriteKitTimingFunctions` for curves SpriteKit's four built-in
  /// modes do not cover.
  func withTimingFunction(_ timingFunction: @escaping SKActionTimingFunction) -> SKAction {
    guard let action = copy() as? SKAction else { return self }
    action.timingFunction = timingFunction
    return action
  }
}
