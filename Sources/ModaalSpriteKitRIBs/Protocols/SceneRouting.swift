// Copyright (c) 2026 Modaal.dev
// Licensed under the MIT License. See LICENSE file for details.

import CombineRIBs

/// A RIB whose surface is a whole scene.
///
/// Deliberately `Routing`, not `ViewableRouting`: a scene RIB does not own a
/// view controller and does not present itself. It exposes its scene, and the
/// *parent* router hands that scene to the `SceneNavigable` for presentation.
/// Keeping presentation in the parent is what lets a scene be swapped with a
/// transition — the child cannot know what it is transitioning from.
///
/// sourcery: CreateMock
public protocol SceneRouting: Routing {
  var scene: SceneControllable { get }
}
