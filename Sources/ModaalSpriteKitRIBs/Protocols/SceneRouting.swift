// Copyright (c) 2026 Modaal.dev
// Licensed under the MIT License. See LICENSE file for details.

import CombineRIBs

/// A RIB whose surface is a whole scene.
///
/// Deliberately `Routing`, not `ViewableRouting`: a scene RIB owns no view
/// controller and does not present itself. It exposes its scene, and the
/// *parent* router hands that scene to the `SceneNavigable` for presentation.
/// Presenting from the parent is what makes a transition possible, since an
/// `SKTransition` needs both the outgoing and the incoming scene and only the
/// parent holds both.
///
/// sourcery: CreateMock
public protocol SceneRouting: Routing {
  var scene: SceneControllable { get }
}
