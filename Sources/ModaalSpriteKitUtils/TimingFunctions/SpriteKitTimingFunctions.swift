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
/// covered by a test asserting exactly that plus its shape. A timing function
/// that misses its endpoints makes an action jump on its first or last frame —
/// the failure looks like a physics glitch, not a maths bug, so it is worth
/// keeping the invariant enforced rather than assumed.
///
/// The elastic curves deliberately overshoot outside `0...1` in the middle of
/// their range; that overshoot is the effect. Everything else stays within
/// `0...1`.
public enum SpriteKitTimingFunctions {

  // MARK: - Linear

  /// No easing: constant velocity.
  public static let easeLinear: SKActionTimingFunction = { $0 }

  // MARK: - Quadratic

  /// Accelerate from rest.
  public static let easeInQuad: SKActionTimingFunction = { t in
    t * t
  }

  /// Decelerate to rest.
  public static let easeOutQuad: SKActionTimingFunction = { t in
    1 - (1 - t) * (1 - t)
  }

  /// Accelerate, then decelerate.
  public static let easeInOutQuad: SKActionTimingFunction = { t in
    t < 0.5
      ? 2 * t * t
      : 1 - pow(-2 * t + 2, 2) / 2
  }

  // MARK: - Cubic

  /// Accelerate from rest, more sharply than quadratic.
  public static let easeInCubic: SKActionTimingFunction = { t in
    t * t * t
  }

  /// Decelerate to rest, more sharply than quadratic.
  public static let easeOutCubic: SKActionTimingFunction = { t in
    1 - pow(1 - t, 3)
  }

  /// Accelerate, then decelerate, more sharply than quadratic.
  public static let easeInOutCubic: SKActionTimingFunction = { t in
    t < 0.5
      ? 4 * t * t * t
      : 1 - pow(-2 * t + 2, 3) / 2
  }

  // MARK: - Quartic

  /// Accelerate from rest, sharply.
  public static let easeInQuart: SKActionTimingFunction = { t in
    t * t * t * t
  }

  /// Decelerate to rest, sharply.
  public static let easeOutQuart: SKActionTimingFunction = { t in
    1 - pow(1 - t, 4)
  }

  /// Accelerate, then decelerate, sharply.
  public static let easeInOutQuart: SKActionTimingFunction = { t in
    t < 0.5
      ? 8 * t * t * t * t
      : 1 - pow(-2 * t + 2, 4) / 2
  }

  // MARK: - Quintic

  /// Accelerate from rest, very sharply.
  public static let easeInQuint: SKActionTimingFunction = { t in
    t * t * t * t * t
  }

  /// Decelerate to rest, very sharply.
  public static let easeOutQuint: SKActionTimingFunction = { t in
    1 - pow(1 - t, 5)
  }

  /// Accelerate, then decelerate, very sharply.
  public static let easeInOutQuint: SKActionTimingFunction = { t in
    t < 0.5
      ? 16 * t * t * t * t * t
      : 1 - pow(-2 * t + 2, 5) / 2
  }

  // MARK: - Sinusoidal

  /// Accelerate from rest, gently — the softest ease-in.
  public static let easeInSine: SKActionTimingFunction = { t in
    1 - cos(t * .pi / 2)
  }

  /// Decelerate to rest, gently — the softest ease-out.
  public static let easeOutSine: SKActionTimingFunction = { t in
    sin(t * .pi / 2)
  }

  /// Accelerate, then decelerate, gently.
  public static let easeInOutSine: SKActionTimingFunction = { t in
    -(cos(.pi * t) - 1) / 2
  }

  // MARK: - Elastic

  /// Wind up past the start before springing to the end.
  public static let easeInElastic: SKActionTimingFunction = { t in
    guard t > 0 else { return 0 }
    guard t < 1 else { return 1 }
    return -pow(2, 10 * t - 10) * sin((10 * t - 10.75) * elasticPeriod)
  }

  /// Overshoot the end, then settle back onto it.
  public static let easeOutElastic: SKActionTimingFunction = { t in
    guard t > 0 else { return 0 }
    guard t < 1 else { return 1 }
    return pow(2, -10 * t) * sin((10 * t - 0.75) * elasticPeriod) + 1
  }

  /// Wind up, spring across, and settle — elastic at both ends.
  public static let easeInOutElastic: SKActionTimingFunction = { t in
    guard t > 0 else { return 0 }
    guard t < 1 else { return 1 }
    return t < 0.5
      ? -(pow(2, 20 * t - 10) * sin((20 * t - 11.125) * elasticHalfPeriod)) / 2
      : (pow(2, -20 * t + 10) * sin((20 * t - 11.125) * elasticHalfPeriod)) / 2 + 1
  }

  // MARK: - Private

  private static let elasticPeriod: Float = 2 * .pi / 3
  private static let elasticHalfPeriod: Float = 2 * .pi / 4.5
}
