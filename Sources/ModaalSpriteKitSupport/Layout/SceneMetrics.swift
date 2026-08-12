// Copyright (c) 2026 Modaal.dev
// Licensed under the MIT License. See LICENSE file for details.

import CoreGraphics
import SpriteKit
import ModaalSpriteKitUtils
import SwiftUI
import UIKit

/// The geometry a layout pass works against: the scene's real size, its
/// anchor point, and the part of it clear of system chrome.
///
/// This type carries no design-time information. A layout authored against a
/// design handout converts the designer's numbers into fractions at authoring
/// time (`220 / referenceWidth`) and multiplies them by the real geometry here
/// at runtime — a `UnitPoint` through `position(at:)`, an extent as
/// `fraction * sceneSize.width`. Absolute point values (touch targets, spacing,
/// corner radii) are used as-is; nothing here scales them.
///
/// **The divide and the multiply must use the same axis**: a fraction of the
/// reference *width* is multiplied by `sceneSize.width`, so the quantity scales
/// by the two screens' width-to-width ratio. Multiplying a width fraction by
/// `sceneSize.height` is not a scale — it ties a horizontal measurement to the
/// device's height, and looks correct on any screen whose aspect ratio happens
/// to match the design's. `position(at:)` keeps the pairing for you: `x` takes
/// the rect's width, `y` its height.
public struct SceneMetrics: Equatable {

  /// The scene's current size.
  public let sceneSize: CGSize

  /// The scene's anchor point, which decides where the origin sits.
  public let anchorPoint: CGPoint

  /// The part of the scene clear of system chrome, in scene coordinates.
  public let safeArea: CGRect

  public init(
    sceneSize: CGSize,
    anchorPoint: CGPoint = .zero,
    safeArea: CGRect? = nil) {
      self.sceneSize = sceneSize
      self.anchorPoint = anchorPoint
      self.safeArea = safeArea ?? CGRect(
        origin: CGPoint(x: -anchorPoint.x * sceneSize.width, y: -anchorPoint.y * sceneSize.height),
        size: sceneSize)
    }

  /// Metrics for a live scene.
  ///
  /// Pass `safeArea` from a `BaseScene`'s `safeAreaFrame`; without it, chrome
  /// laid out at the scene edges sits under the notch.
  public init(scene: SKScene, safeArea: CGRect? = nil) {
    self.init(
      sceneSize: scene.size,
      anchorPoint: scene.anchorPoint,
      safeArea: safeArea)
  }

  /// The whole scene, in scene coordinates.
  public var frame: CGRect {
    CGRect(
      origin: CGPoint(x: -anchorPoint.x * sceneSize.width, y: -anchorPoint.y * sceneSize.height),
      size: sceneSize)
  }

  /// The scene-space position of a normalized point in the full scene.
  ///
  /// `.center` is the middle, `.topLeading` the top-left corner, and so on —
  /// correct for any `anchorPoint`.
  public func position(at unitPoint: UnitPoint) -> CGPoint {
    position(at: unitPoint, in: frame)
  }

  /// The scene-space position of a normalized point inside the safe area.
  ///
  /// Use this for anything that must clear system chrome: score labels, close
  /// buttons, the top of a HUD.
  public func safeAreaPosition(at unitPoint: UnitPoint) -> CGPoint {
    position(at: unitPoint, in: safeArea)
  }

  /// The scene-space position of a normalized point inside an arbitrary rect.
  ///
  /// `UnitPoint.y` runs top-down, matching SwiftUI; scene coordinates run
  /// bottom-up, so the y axis is flipped here rather than at every call site.
  public func position(at unitPoint: UnitPoint, in rect: CGRect) -> CGPoint {
    CGPoint(
      x: rect.minX + rect.width * unitPoint.x,
      y: rect.maxY - rect.height * unitPoint.y)
  }
}
