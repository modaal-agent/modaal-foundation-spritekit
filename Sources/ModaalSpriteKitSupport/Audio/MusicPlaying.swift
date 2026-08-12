// Copyright (c) 2026 Modaal.dev
// Licensed under the MIT License. See LICENSE file for details.

import Combine
import Foundation

/// Background music: one looping track at a time.
///
/// Separate from `SoundEffectsPlaying` because the two want opposite things —
/// effects are many, short, and overlapping; music is one, long, and must
/// survive interruptions, backgrounding, and someone unplugging their
/// headphones.
///
/// sourcery: CreateMock
public protocol MusicPlaying: AnyObject {
  /// The current music volume, `0...1`.
  var currentVolume: Float { get }

  /// Volume changes, for settings UI that reflects the stored value.
  var volumePublisher: AnyPublisher<Float, Never> { get }

  /// Whether a track is currently audible.
  var isPlaying: Bool { get }

  /// Start a track, replacing whatever was playing.
  ///
  /// `fadeIn` of `0` starts at full volume immediately.
  func play(url: URL, loop: Bool, fadeIn: TimeInterval)

  /// Stop and release the current track.
  func stop()

  /// Set and persist the music volume. Values outside `0...1` are clamped.
  func setVolume(_ volume: Float)
}

public extension MusicPlaying {
  func play(url: URL) {
    play(url: url, loop: true, fadeIn: 0)
  }

  func play(url: URL, fadeIn: TimeInterval) {
    play(url: url, loop: true, fadeIn: fadeIn)
  }
}

/// Configuration of the shared audio session for a game's background music.
///
/// Wrapped so `BackgroundMusicPlayer` can be tested without touching the
/// process-wide `AVAudioSession` singleton.
///
/// sourcery: CreateMock
public protocol AudioSessionActivating: AnyObject {
  /// Put the session in a category that mixes with other apps' audio and
  /// honours the ringer switch, then activate it.
  ///
  /// This is the right category for game music: someone playing with their own
  /// podcast on should keep hearing the podcast, and nobody expects a game to
  /// play through a silenced phone. Games that must be heard over the silent
  /// switch — a rhythm game, say — want `.playback` instead, which is a
  /// product decision, not a default.
  func activateAmbientPlayback() throws
}
