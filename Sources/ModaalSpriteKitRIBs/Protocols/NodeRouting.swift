// Copyright (c) 2026 Modaal.dev
// Licensed under the MIT License. See LICENSE file for details.

import CombineRIBs

/// A RIB whose surface is a node inside someone else's scene.
///
/// Like `SceneRouting`, deliberately `Routing` rather than `ViewableRouting`:
/// the RIB owns its node but not where that node hangs. The parent decides the
/// host scene, the position, and the z-plane — see `attachNode(_:in:at:)`.
///
/// Reach for this shape by default. A screen built as a node can be attached
/// to a menu scene and to a gameplay scene without any change to its
/// interactor; a screen built as a scene can only be presented.
///
/// sourcery: CreateMock
public protocol NodeRouting: Routing {
  var node: NodeControllable { get }
}
