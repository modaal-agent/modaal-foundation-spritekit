// Copyright (c) 2026 Modaal.dev
// Licensed under the MIT License. See LICENSE file for details.

import SpriteKit

/// The presentation seam between routers and the `SKView` that draws.
///
/// Routers depend on this protocol, never on `SceneNavigator` (or on `SKView`)
/// directly, so a RIB can be tested against a double and re-hosted in a
/// different container.
///
/// sourcery: CreateMock
public protocol SceneNavigable: AnyObject {
  /// The view the scenes are presented in.
  var skView: SKView { get }

  /// Present a scene, replacing whatever is on screen.
  ///
  /// `completion` runs when the outgoing scene has actually left the view —
  /// after the transition finishes, not when it starts. Detach the outgoing
  /// RIB there and nowhere else: detaching before the transition ends tears
  /// down the scene mid-animation, and the transition renders the teardown.
  func presentScene(_ scene: SceneControllable, transition: SKTransition?, completion: (() -> Void)?)

  /// Parent a node inside an existing scene.
  func presentNode(_ node: NodeControllable, in parent: SKNode, position: CGPoint, completion: (() -> Void)?)

  /// Remove a node from its parent.
  func dismissNode(_ node: NodeControllable, completion: (() -> Void)?)

  /// Toggle the FPS / node-count / draw-count overlays.
  func setShowsDebugStats(_ show: Bool)
}

// Protocol requirements cannot carry default arguments, so the common call
// shapes are spelled as distinct arities here. A conforming type implements
// only the full-arity requirement; these forward to it.
public extension SceneNavigable {
  func presentScene(_ scene: SceneControllable) {
    presentScene(scene, transition: nil, completion: nil)
  }

  func presentScene(_ scene: SceneControllable, transition: SKTransition?) {
    presentScene(scene, transition: transition, completion: nil)
  }

  func presentNode(_ node: NodeControllable, in parent: SKNode, position: CGPoint) {
    presentNode(node, in: parent, position: position, completion: nil)
  }

  func dismissNode(_ node: NodeControllable) {
    dismissNode(node, completion: nil)
  }
}
