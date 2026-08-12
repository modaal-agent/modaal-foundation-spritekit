// Copyright (c) 2026 Modaal.dev
// Licensed under the MIT License. See LICENSE file for details.

import SpriteKit

/// The surface an in-scene RIB exposes — one node, to be parented somewhere
/// inside a scene that already exists.
///
/// Most screens in a SpriteKit app are nodes, not scenes: a scene is the whole
/// drawing surface, and swapping it costs a transition. Panels, popups, boards
/// and games live as nodes inside the scene that hosts them.
///
/// sourcery: CreateMock
public protocol NodeControllable: AnyObject {
  var skNode: SKNode { get }
}

extension SKNode: NodeControllable {
  public var skNode: SKNode { self }
}
