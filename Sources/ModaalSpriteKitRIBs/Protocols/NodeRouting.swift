// Copyright (c) 2026 Modaal.dev
// Licensed under the MIT License. See LICENSE file for details.

import CombineRIBs

/// A RIB whose surface is a node inside someone else's scene.
///
/// Like `SceneRouting`, deliberately `Routing` rather than `ViewableRouting`:
/// the RIB owns its node but not where that node hangs. The parent decides the
/// host scene, the position, and the z-plane — see `attachNode(_:in:at:)`.
///
/// This is the shape to reach for by default. Building a screen as a node
/// rather than a scene keeps it re-hostable: it can be dropped into a menu
/// scene today and into a different app's scene tomorrow without touching its
/// interactor.
///
/// sourcery: CreateMock
public protocol NodeRouting: Routing {
  var node: NodeControllable { get }
}
