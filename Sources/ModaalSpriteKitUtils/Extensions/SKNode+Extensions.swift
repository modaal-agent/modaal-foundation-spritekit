// Copyright (c) 2026 Modaal.dev
// Licensed under the MIT License. See LICENSE file for details.

import SpriteKit

public extension SKNode {
  /// The first descendant with the given name, searched breadth-first.
  ///
  /// `childNode(withName:)` only matches direct children unless the name is
  /// written as a search path; this walks the whole subtree so a node can be
  /// found without encoding its depth at the call site. Returns `nil` when no
  /// descendant matches.
  func searchNode(named name: String) -> SKNode? {
    if let direct = childNode(withName: name) {
      return direct
    }

    var queue = children
    var index = 0
    while index < queue.count {
      let node = queue[index]
      index += 1
      if node.name == name {
        return node
      }
      queue.append(contentsOf: node.children)
    }
    return nil
  }

  /// Every descendant with the given name, in breadth-first order.
  func searchNodes(named name: String) -> [SKNode] {
    var result = [SKNode]()
    var queue = children
    var index = 0
    while index < queue.count {
      let node = queue[index]
      index += 1
      if node.name == name {
        result.append(node)
      }
      queue.append(contentsOf: node.children)
    }
    return result
  }
}

public extension SKNode {
  /// Rasterize the node and its subtree into a texture.
  ///
  /// Flattening a static composite (a rendered board, a finished label stack)
  /// into one sprite trades a one-off render for a permanently smaller node
  /// count and draw count. It is expensive — do it off the animation path,
  /// behind a loading gate, not per frame.
  ///
  /// Pass a shared renderer when rasterizing several nodes in a row; the
  /// default allocates a throwaway `SKView` per call.
  func textureFromSelf(renderer: SKView = SKView()) -> SKTexture? {
    renderer.texture(from: self)
  }

  /// The node's subtree flattened into a single sprite.
  ///
  /// Returns an empty sprite when rasterization fails (an empty subtree, or a
  /// node whose accumulated frame is zero-sized), so callers get a node to
  /// position rather than an optional to unwrap.
  func nodeFromOwnTexture(renderer: SKView = SKView()) -> SKSpriteNode {
    guard let texture = textureFromSelf(renderer: renderer) else {
      return SKSpriteNode()
    }
    return SKSpriteNode(texture: texture)
  }
}
