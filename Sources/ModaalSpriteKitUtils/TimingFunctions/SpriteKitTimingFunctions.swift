// Copyright (c) 2026 Modaal.dev
// Licensed under the MIT License. See LICENSE file for details.

import Foundation
import SpriteKit

/// Easing curves for `SKAction.withTimingFunction(_:)`.
///
/// SpriteKit ships four timing modes (`linear`, `easeIn`, `easeOut`,
/// `easeInEaseOut`) and no way to pick a sharper or softer curve. These are the
/// standard easing family, expressed as `SKActionTimingFunction`s:
///
/// ```swift
/// node.run(.move(to: target, duration: 0.4)
///   .withTimingFunction(SpriteKitTimingFunctions.easeOutElastic))
/// ```
///
/// Every curve here satisfies `f(0) == 0` and `f(1) == 1`, and each one is
/// covered by a test asserting exactly that plus its shape. A curve that misses
/// either endpoint makes the action it times jump on its first or last frame,
/// which shows up as a node appearing to skip rather than as an obviously
/// wrong number, so the endpoints are asserted rather than assumed.
///
/// The elastic and back curves deliberately overshoot outside `0...1` in the
/// middle of their range; that overshoot is the effect. The bounce curves stay
/// within `0...1` but rebound off their resting value on the bouncing end —
/// also the effect. Everything else stays within `0...1` and increases
/// monotonically.
public enum SpriteKitTimingFunctions {

  /// `SKActionTimingFunction` with the `@Sendable` these pure curves actually
  /// satisfy — SpriteKit's own typealias predates concurrency checking, and a
  /// stored global of a non-`Sendable` function type is a concurrency warning.
  /// `Curve` converts implicitly wherever an `SKActionTimingFunction` is
  /// expected.
  public typealias Curve = @Sendable (Float) -> Float

  // MARK: - Linear

  /// No easing: constant velocity.
  public static let easeLinear: Curve = { $0 }

  // MARK: - Quadratic

  /// Accelerate from rest.
  public static let easeInQuad: Curve = { t in
    t * t
  }

  /// Decelerate to rest.
  public static let easeOutQuad: Curve = { t in
    1 - (1 - t) * (1 - t)
  }

  /// Accelerate, then decelerate.
  public static let easeInOutQuad: Curve = { t in
    t < 0.5
      ? 2 * t * t
      : 1 - pow(-2 * t + 2, 2) / 2
  }

  // MARK: - Cubic

  /// Accelerate from rest, more sharply than quadratic.
  public static let easeInCubic: Curve = { t in
    t * t * t
  }

  /// Decelerate to rest, more sharply than quadratic.
  public static let easeOutCubic: Curve = { t in
    1 - pow(1 - t, 3)
  }

  /// Accelerate, then decelerate, more sharply than quadratic.
  public static let easeInOutCubic: Curve = { t in
    t < 0.5
      ? 4 * t * t * t
      : 1 - pow(-2 * t + 2, 3) / 2
  }

  // MARK: - Quartic

  /// Accelerate from rest, sharply.
  public static let easeInQuart: Curve = { t in
    t * t * t * t
  }

  /// Decelerate to rest, sharply.
  public static let easeOutQuart: Curve = { t in
    1 - pow(1 - t, 4)
  }

  /// Accelerate, then decelerate, sharply.
  public static let easeInOutQuart: Curve = { t in
    t < 0.5
      ? 8 * t * t * t * t
      : 1 - pow(-2 * t + 2, 4) / 2
  }

  // MARK: - Quintic

  /// Accelerate from rest, very sharply.
  public static let easeInQuint: Curve = { t in
    t * t * t * t * t
  }

  /// Decelerate to rest, very sharply.
  public static let easeOutQuint: Curve = { t in
    1 - pow(1 - t, 5)
  }

  /// Accelerate, then decelerate, very sharply.
  public static let easeInOutQuint: Curve = { t in
    t < 0.5
      ? 16 * t * t * t * t * t
      : 1 - pow(-2 * t + 2, 5) / 2
  }

  // MARK: - Sinusoidal

  /// Accelerate from rest, gently — the softest ease-in.
  public static let easeInSine: Curve = { t in
    1 - cos(t * .pi / 2)
  }

  /// Decelerate to rest, gently — the softest ease-out.
  public static let easeOutSine: Curve = { t in
    sin(t * .pi / 2)
  }

  /// Accelerate, then decelerate, gently.
  public static let easeInOutSine: Curve = { t in
    -(cos(.pi * t) - 1) / 2
  }

  // MARK: - Elastic

  /// Wind up past the start before springing to the end.
  public static let easeInElastic: Curve = { t in
    guard t > 0 else { return 0 }
    guard t < 1 else { return 1 }
    return -pow(2, 10 * t - 10) * sin((10 * t - 10.75) * elasticPeriod)
  }

  /// Overshoot the end, then settle back onto it.
  public static let easeOutElastic: Curve = { t in
    guard t > 0 else { return 0 }
    guard t < 1 else { return 1 }
    return pow(2, -10 * t) * sin((10 * t - 0.75) * elasticPeriod) + 1
  }

  /// Wind up, spring across, and settle — elastic at both ends.
  public static let easeInOutElastic: Curve = { t in
    guard t > 0 else { return 0 }
    guard t < 1 else { return 1 }
    return t < 0.5
      ? -(pow(2, 20 * t - 10) * sin((20 * t - 11.125) * elasticHalfPeriod)) / 2
      : (pow(2, -20 * t + 10) * sin((20 * t - 11.125) * elasticHalfPeriod)) / 2 + 1
  }

  // MARK: - Back

  /// Pull back past the start before accelerating to the end.
  public static let easeInBack: Curve = { t in
    (backOvershoot + 1) * t * t * t - backOvershoot * t * t
  }

  /// Overshoot the end, then ease back onto it — the classic pop-in.
  public static let easeOutBack: Curve = { t in
    1 + (backOvershoot + 1) * pow(t - 1, 3) + backOvershoot * pow(t - 1, 2)
  }

  /// Pull back, cross, and overshoot — back at both ends.
  public static let easeInOutBack: Curve = { t in
    t < 0.5
      ? pow(2 * t, 2) * ((backHalfOvershoot + 1) * 2 * t - backHalfOvershoot) / 2
      : (pow(2 * t - 2, 2) * ((backHalfOvershoot + 1) * (2 * t - 2) + backHalfOvershoot) + 2) / 2
  }

  // MARK: - Bounce

  /// Gather momentum in shrinking bounces, then accelerate to the end.
  public static let easeInBounce: Curve = { t in
    1 - bounceOut(1 - t)
  }

  /// Arrive at the end, then bounce off it in shrinking rebounds.
  public static let easeOutBounce: Curve = { t in
    bounceOut(t)
  }

  /// Bounce away from the start and onto the end.
  public static let easeInOutBounce: Curve = { t in
    t < 0.5
      ? (1 - bounceOut(1 - 2 * t)) / 2
      : (1 + bounceOut(2 * t - 1)) / 2
  }

  // MARK: - Private

  private static let elasticPeriod: Float = 2 * .pi / 3
  private static let elasticHalfPeriod: Float = 2 * .pi / 4.5

  // ~10% overshoot; the in-out variant compensates for its halved travel.
  private static let backOvershoot: Float = 1.70158
  private static let backHalfOvershoot: Float = 1.70158 * 1.525

  /// The shared bounce shape: four parabolic arcs whose peaks all touch 1,
  /// with rebound heights of 25%, 6.25% and 1.5625% of the travel.
  private static func bounceOut(_ t: Float) -> Float {
    let strength: Float = 7.5625
    let interval: Float = 2.75

    if t < 1 / interval {
      return strength * t * t
    } else if t < 2 / interval {
      let t = t - 1.5 / interval
      return strength * t * t + 0.75
    } else if t < 2.5 / interval {
      let t = t - 2.25 / interval
      return strength * t * t + 0.9375
    } else {
      let t = t - 2.625 / interval
      return strength * t * t + 0.984375
    }
  }
}
