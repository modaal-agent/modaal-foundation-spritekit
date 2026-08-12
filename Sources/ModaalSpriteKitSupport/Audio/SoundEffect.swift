// Copyright (c) 2026 Modaal.dev
// Licensed under the MIT License. See LICENSE file for details.

import Foundation

/// One sound effect the app can play.
///
/// Usually an enum in the feature package that owns the sounds:
///
/// ```swift
/// enum GameSound: String, CaseIterable, SoundEffect {
///   case tap, score
///
///   var url: URL { Bundle.module.url(forResource: rawValue, withExtension: "caf")! }
///   var playerCount: Int { self == .tap ? 4 : 1 }
/// }
/// ```
public protocol SoundEffect {
  /// Stable identity for this effect's player pool. Two effects sharing a key
  /// share a pool, so keys must be unique across every enum the app preloads.
  var key: String { get }

  /// Where the audio file lives.
  var url: URL { get }

  /// How many copies of this effect may overlap.
  ///
  /// One player can only be playing once. A tap sound fired faster than it
  /// finishes needs several; a jingle needs one. Every player is decoded and
  /// held in memory, so this is a budget, not a wish.
  var playerCount: Int { get }
}

public extension SoundEffect {
  var playerCount: Int { 1 }
}

public extension SoundEffect where Self: RawRepresentable, Self.RawValue == String {
  var key: String { rawValue }
}
