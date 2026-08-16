// Copyright (c) 2026 Modaal.dev
// Licensed under the MIT License. See LICENSE file for details.

import CoreGraphics
import SwiftUI

// Scene layout is arithmetic on points and sizes: half of this, plus that
// inset, times a unit fraction of the scene. These operators let that be
// written as one expression instead of a component-by-component construction
// of a new `CGPoint` or `CGSize`.
//
// Conventions:
// - `CGSize` composes with `CGSize` component-wise, and with a scalar on every
//   component.
// - `UnitPoint` multiplies a size or point to take a normalized fraction of it
//   (`size * .center` is the middle of `size`), so a scene can lay out against
//   a reference size rather than against hard-coded coordinates.
// - These are value operations on CoreGraphics types. They touch no node, so
//   none of them can change SpriteKit state.

public extension CGSize {
  init(_ value: CGFloat) {
    self.init(width: value, height: value)
  }

  /// The size read as an offset from the origin.
  var asPoint: CGPoint {
    .init(x: width, y: height)
  }

  static func + (lhs: CGSize, rhs: CGSize) -> CGSize {
    .init(width: lhs.width + rhs.width, height: lhs.height + rhs.height)
  }

  static func + (lhs: CGSize, scalar: CGFloat) -> CGSize {
    .init(width: lhs.width + scalar, height: lhs.height + scalar)
  }

  static func += (lhs: inout CGSize, rhs: CGSize) {
    lhs = lhs + rhs
  }

  static func += (lhs: inout CGSize, scalar: CGFloat) {
    lhs = lhs + scalar
  }

  static func - (lhs: CGSize, rhs: CGSize) -> CGSize {
    .init(width: lhs.width - rhs.width, height: lhs.height - rhs.height)
  }

  static func - (lhs: CGSize, scalar: CGFloat) -> CGSize {
    .init(width: lhs.width - scalar, height: lhs.height - scalar)
  }

  static func -= (lhs: inout CGSize, rhs: CGSize) {
    lhs = lhs - rhs
  }

  static func -= (lhs: inout CGSize, scalar: CGFloat) {
    lhs = lhs - scalar
  }

  static func * (lhs: CGSize, rhs: CGSize) -> CGSize {
    .init(width: lhs.width * rhs.width, height: lhs.height * rhs.height)
  }

  static func * (lhs: CGSize, scalar: CGFloat) -> CGSize {
    .init(width: lhs.width * scalar, height: lhs.height * scalar)
  }

  static func *= (lhs: inout CGSize, scalar: CGFloat) {
    lhs = lhs * scalar
  }

  static func / (lhs: CGSize, rhs: CGSize) -> CGSize {
    .init(width: lhs.width / rhs.width, height: lhs.height / rhs.height)
  }

  static func / (lhs: CGSize, scalar: CGFloat) -> CGSize {
    .init(width: lhs.width / scalar, height: lhs.height / scalar)
  }

  static func /= (lhs: inout CGSize, scalar: CGFloat) {
    lhs = lhs / scalar
  }

  /// The fraction of the size addressed by a normalized point.
  static func * (lhs: CGSize, rhs: UnitPoint) -> CGSize {
    .init(width: lhs.width * rhs.x, height: lhs.height * rhs.y)
  }

  static func * (lhs: UnitPoint, rhs: CGSize) -> CGSize {
    rhs * lhs
  }
}

public extension CGPoint {
  init(_ value: CGFloat) {
    self.init(x: value, y: value)
  }

  /// The point read as a displacement.
  var asVector: CGVector {
    .init(dx: x, dy: y)
  }

  /// The point read as an extent from the origin.
  var asSize: CGSize {
    .init(width: x, height: y)
  }

  static func + (lhs: CGPoint, rhs: CGPoint) -> CGPoint {
    .init(x: lhs.x + rhs.x, y: lhs.y + rhs.y)
  }

  static func + (lhs: CGPoint, rhs: CGSize) -> CGPoint {
    .init(x: lhs.x + rhs.width, y: lhs.y + rhs.height)
  }

  static func + (lhs: CGPoint, rhs: CGVector) -> CGPoint {
    .init(x: lhs.x + rhs.dx, y: lhs.y + rhs.dy)
  }

  static func += (lhs: inout CGPoint, rhs: CGPoint) {
    lhs = lhs + rhs
  }

  static func += (lhs: inout CGPoint, rhs: CGVector) {
    lhs = lhs + rhs
  }

  static func - (lhs: CGPoint, rhs: CGPoint) -> CGPoint {
    .init(x: lhs.x - rhs.x, y: lhs.y - rhs.y)
  }

  static func - (lhs: CGPoint, rhs: CGSize) -> CGPoint {
    .init(x: lhs.x - rhs.width, y: lhs.y - rhs.height)
  }

  static func - (lhs: CGPoint, scalar: CGFloat) -> CGPoint {
    .init(x: lhs.x - scalar, y: lhs.y - scalar)
  }

  static func -= (lhs: inout CGPoint, rhs: CGPoint) {
    lhs = lhs - rhs
  }

  static func -= (lhs: inout CGPoint, scalar: CGFloat) {
    lhs = lhs - scalar
  }

  static func * (lhs: CGPoint, rhs: CGPoint) -> CGPoint {
    .init(x: lhs.x * rhs.x, y: lhs.y * rhs.y)
  }

  static func * (lhs: CGPoint, rhs: CGSize) -> CGPoint {
    .init(x: lhs.x * rhs.width, y: lhs.y * rhs.height)
  }

  static func * (lhs: CGPoint, scalar: CGFloat) -> CGPoint {
    .init(x: lhs.x * scalar, y: lhs.y * scalar)
  }

  static func *= (lhs: inout CGPoint, scalar: CGFloat) {
    lhs = lhs * scalar
  }

  static func / (lhs: CGPoint, rhs: CGPoint) -> CGPoint {
    .init(x: lhs.x / rhs.x, y: lhs.y / rhs.y)
  }

  static func / (lhs: CGPoint, scalar: CGFloat) -> CGPoint {
    .init(x: lhs.x / scalar, y: lhs.y / scalar)
  }

  static func /= (lhs: inout CGPoint, scalar: CGFloat) {
    lhs = lhs / scalar
  }

  /// The fraction of the point addressed by a normalized point.
  static func * (lhs: CGPoint, rhs: UnitPoint) -> CGPoint {
    .init(x: lhs.x * rhs.x, y: lhs.y * rhs.y)
  }

  static func * (lhs: UnitPoint, rhs: CGPoint) -> CGPoint {
    rhs * lhs
  }

  func lengthSquared() -> CGFloat {
    x * x + y * y
  }

  func length() -> CGFloat {
    sqrt(lengthSquared())
  }

  /// The straight-line distance to another point.
  func distance(to point: CGPoint) -> CGFloat {
    (point - self).length()
  }

  /// The squared distance to another point — for comparisons ("which is
  /// closer?", "within radius r?") it gives the same answer as `distance(to:)`
  /// with the square root skipped; compare against `r * r`.
  func distanceSquared(to point: CGPoint) -> CGFloat {
    (point - self).lengthSquared()
  }

  /// The unit vector in this point's direction, or `.zero` for the origin
  /// (dividing by a zero length would otherwise yield `NaN` coordinates that
  /// silently propagate into node positions).
  func normalized() -> CGPoint {
    let length = length()
    guard length > 0 else { return .zero }
    return .init(x: x / length, y: y / length)
  }

  /// Whether two points land on the same whole-pixel coordinate, for hit
  /// testing and snap-to-grid checks where sub-pixel drift from a transform
  /// should not count as a difference.
  func isEqualRounded(to point: CGPoint) -> Bool {
    x.rounded() == point.x.rounded() && y.rounded() == point.y.rounded()
  }
}

public extension CGVector {
  init(_ value: CGFloat) {
    self.init(dx: value, dy: value)
  }

  /// The displacement read as a position.
  var asPoint: CGPoint {
    .init(x: dx, y: dy)
  }

  static func + (lhs: CGVector, rhs: CGVector) -> CGVector {
    .init(dx: lhs.dx + rhs.dx, dy: lhs.dy + rhs.dy)
  }

  static func - (lhs: CGVector, rhs: CGVector) -> CGVector {
    .init(dx: lhs.dx - rhs.dx, dy: lhs.dy - rhs.dy)
  }

  static func * (lhs: CGVector, scalar: CGFloat) -> CGVector {
    .init(dx: lhs.dx * scalar, dy: lhs.dy * scalar)
  }

  static func / (lhs: CGVector, scalar: CGFloat) -> CGVector {
    .init(dx: lhs.dx / scalar, dy: lhs.dy / scalar)
  }
}

public extension CGRect {
  /// A rect centred on the origin — the frame a node occupies in its own
  /// coordinate space when its anchor point is the centre.
  init(centeredOn center: CGPoint, size: CGSize) {
    self.init(origin: center - (size / 2).asPoint, size: size)
  }

  static func * (lhs: CGRect, rhs: CGSize) -> CGRect {
    .init(origin: lhs.origin * rhs, size: lhs.size * rhs)
  }

  static func * (lhs: CGRect, scalar: CGFloat) -> CGRect {
    .init(origin: lhs.origin * scalar, size: lhs.size * scalar)
  }
}

public extension UnitPoint {
  var cgPoint: CGPoint {
    .init(x: x, y: y)
  }
}

/// Constrain a value to a closed range.
public func clamp<T: Comparable>(_ value: T, min minValue: T, max maxValue: T) -> T {
  max(minValue, min(value, maxValue))
}

/// Linear interpolation between two values, proportional to the given progress.
/// When `progress` is 0, returns `a`; when `progress` is 1, returns `b`.
/// Progress is not clamped — overshoot is meaningful for spring-like motion.
public func lerp(_ a: CGFloat, _ b: CGFloat, _ progress: CGFloat) -> CGFloat {
  a * (1.0 - progress) + b * progress
}

/// Linear interpolation between two points.
public func lerp(_ a: CGPoint, _ b: CGPoint, _ progress: CGFloat) -> CGPoint {
  .init(x: lerp(a.x, b.x, progress), y: lerp(a.y, b.y, progress))
}

/// Linear interpolation between two sizes.
public func lerp(_ a: CGSize, _ b: CGSize, _ progress: CGFloat) -> CGSize {
  .init(width: lerp(a.width, b.width, progress), height: lerp(a.height, b.height, progress))
}
