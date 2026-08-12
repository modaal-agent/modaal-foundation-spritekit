// Copyright (c) 2026 Modaal.dev
// Licensed under the MIT License. See LICENSE file for details.

import Combine
import Foundation

/// Short, overlapping sound effects.
///
/// Interactors and scenes depend on this, never on `AVAudioPlayer`. Effects
/// are preloaded behind the splash gate — decoding on first play is audible as
/// a delay between the tap and the sound.
///
/// sourcery: CreateMock
public protocol SoundEffectsPlaying: AnyObject {
  /// The current effects volume, `0...1`.
  var currentVolume: Float { get }

  /// Volume changes, for settings UI that reflects the stored value.
  var volumePublisher: AnyPublisher<Float, Never> { get }

  /// Decode and prepare players for these effects.
  ///
  /// Effects that fail to load are skipped; playing them is a no-op rather
  /// than a crash. Call from the resources-loading worker, not from a scene.
  func preload(_ effects: [any SoundEffect])

  /// Play an effect, if a free player is available.
  ///
  /// Dropping the sound when every player in the pool is busy is deliberate:
  /// stealing a player mid-playback is more noticeable than a missing repeat.
  func play(_ effect: any SoundEffect)

  /// Set and persist the effects volume. Values outside `0...1` are clamped.
  func setVolume(_ volume: Float)
}
