// Copyright (c) 2026 Modaal.dev
// Licensed under the MIT License. See LICENSE file for details.

import AVFoundation
import Foundation

/// One preloaded audio player.
///
/// `AVAudioPlayer` conforms as-is; the protocol exists so pool and playback
/// logic can be exercised without decoding real audio in a test.
public protocol AudioPlaying: AnyObject {
  var isPlaying: Bool { get }
  var volume: Float { get set }

  /// How many times to repeat after the first play; `-1` loops forever.
  var numberOfLoops: Int { get set }

  @discardableResult
  func prepareToPlay() -> Bool

  @discardableResult
  func play() -> Bool

  func pause()
  func stop()
}

extension AVAudioPlayer: AudioPlaying {}

/// Builds a player for a file URL.
///
/// Injected into the sound and music services so the composition root — and
/// tests — decide what "a player" is.
public typealias AudioPlayerFactory = (URL) throws -> AudioPlaying

/// The default factory: a real `AVAudioPlayer`.
public let makeAVAudioPlayer: AudioPlayerFactory = { url in
  try AVAudioPlayer(contentsOf: url)
}
