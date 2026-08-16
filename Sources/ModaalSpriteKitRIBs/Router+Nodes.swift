// Copyright (c) 2026 Modaal.dev
// Licensed under the MIT License. See LICENSE file for details.

import CombineRIBs
import SpriteKit
import ModaalSpriteKitUtils

/// Attaching and detaching in-scene child RIBs.
///
/// Every router that hosts node children needs the same four lines — attach
/// the child, parent its node, and the reverse — so they live here instead of
/// being copied into each router.
public extension Router {

  /// Attach a node RIB and parent its node.
  ///
  /// The RIB is attached *before* its node enters the tree, so the child's
  /// interactor is already active when its node starts running actions or
  /// receiving touches. Callbacks emitted during setup would otherwise land on
  /// an inactive interactor and be dropped.
  ///
  /// Set `zPosition` on the child's node before calling — from one z-plane
  /// registry, not from a literal at the call site.
  func attachNode(_ child: NodeRouting, in parent: SKNode, at position: CGPoint = .zero) {
    attachChild(child)

    let node = child.node.skNode
    node.position = position
    parent.addChild(node)
  }

  /// Attach a node RIB at the centre of a scene.
  ///
  /// Honours the scene's `anchorPoint`, so this lands in the middle whether
  /// the scene's origin is bottom-left (the SpriteKit default) or centred.
  func attachNode(_ child: NodeRouting, centeredIn scene: SKScene) {
    attachNode(child, in: scene, at: (CGPoint(0.5) - scene.anchorPoint) * scene.size)
  }

  /// Remove a node RIB's node and detach the RIB.
  ///
  /// The node leaves the tree first: the RIB stays active until its surface is
  /// gone, so a teardown callback still has a live interactor to run on.
  ///
  /// This does not animate. Run slide-outs and fades in the interactor and
  /// call this from the animation's completion, so the RIB is still attached
  /// while its exit animation plays.
  func detachNode(_ child: NodeRouting, completion: (() -> Void)? = nil) {
    child.node.skNode.removeFromParent()
    detachChild(child)
    completion?()
  }

  /// The first attached child of the given routing type.
  ///
  /// Use this instead of indexing into `children`. Position-based lookup
  /// (`children.last as? SomeRouting`) reads whichever child is last, so it
  /// returns the wrong RIB — or `nil` — as soon as the router attaches a
  /// second child that outlives the first.
  ///
  /// `CombineRIBs` also offers `lastChild(typeOf:)` and `hasNoChild(typeOf:)`
  /// for the same reason.
  func firstChild<ChildRouting>(ofType type: ChildRouting.Type) -> ChildRouting? {
    children.first { $0 is ChildRouting } as? ChildRouting
  }
}
