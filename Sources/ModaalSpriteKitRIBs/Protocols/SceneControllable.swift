// Copyright (c) 2026 Modaal.dev
// Licensed under the MIT License. See LICENSE file for details.

import SpriteKit

/// The SpriteKit analogue of `ViewControllable`: the surface a scene RIB
/// exposes to whoever presents it.
///
/// A Router talks to its own scene through this protocol rather than through a
/// concrete `SKScene` subclass, so a parent can present a child's surface
/// without knowing what the child draws.
///
/// sourcery: CreateMock
public protocol SceneControllable: AnyObject {
  var skScene: SKScene { get }
}

extension SKScene: SceneControllable {
  public var skScene: SKScene { self }
}
