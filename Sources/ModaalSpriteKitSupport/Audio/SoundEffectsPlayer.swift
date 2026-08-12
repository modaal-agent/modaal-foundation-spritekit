// Copyright (c) 2026 Modaal.dev
// Licensed under the MIT License. See LICENSE file for details.

import Combine
import ModaalCombine
import Foundation
import ModaalSpriteKitUtils

/// Pooled `AVAudioPlayer` sound effects.
///
/// Each effect owns a small pool of preloaded players, rotated least-recently
/// used. That is what lets a tap sound overlap itself without the decode cost
/// of building a player per play — and without one player cutting off its own
/// previous note.
///
/// Thread-safe: preloading typically runs on a worker while playback is
/// triggered from scene touch handlers on the main thread.
public final class SoundEffectsPlayer: SoundEffectsPlaying {

  public var currentVolume: Float {
    volumeSubject.value
  }

  public var volumePublisher: AnyPublisher<Float, Never> {
    volumeSubject.eraseToAnyPublisher()
  }

  /// - Parameters:
  ///   - makePlayer: How to build a player for a file URL.
  ///   - userDefaults: Where the volume is persisted.
  ///   - volumeKey: The defaults key holding the volume.
  ///   - defaultVolume: Volume on first launch.
  public init(
    makePlayer: @escaping AudioPlayerFactory = makeAVAudioPlayer,
    userDefaults: UserDefaults = .standard,
    volumeKey: String = "SoundEffectsPlayer.volume",
    defaultVolume: Float = 0.5) {
      self.makePlayer = makePlayer
      self.userDefaults = userDefaults
      self.volumeKey = volumeKey

      let stored = (userDefaults.object(forKey: volumeKey) as? Float) ?? defaultVolume
      volumeSubject = CurrentValueSubject(clamp(stored, min: 0, max: 1))
    }

  // MARK: - SoundEffectsPlaying

  public func preload(_ effects: [any SoundEffect]) {
    let volume = currentVolume

    for effect in effects {
      let players = (0..<max(1, effect.playerCount)).compactMap { _ -> AudioPlaying? in
        // A missing or unreadable sound file must not take the app down: the
        // effect simply becomes silent, and the app is still playable.
        guard let player = try? makePlayer(effect.url) else { return nil }
        player.volume = volume
        player.prepareToPlay()
        return player
      }

      lock.lock()
      pools[effect.key] = players
      lock.unlock()
    }
  }

  public func play(_ effect: any SoundEffect) {
    let volume = currentVolume

    lock.lock()
    guard var players = pools[effect.key],
          !players.isEmpty,
          let index = players.firstIndex(where: { !$0.isPlaying }) else {
      lock.unlock()
      return
    }

    let player = players.remove(at: index)
    players.append(player)
    // Write the rotated pool back. `players` is a value-type copy; mutating it
    // and dropping it on the floor — which is what a `[pool]`-style capture
    // does — leaves the rotation as a silent no-op and sends every play to the
    // same end of the pool.
    pools[effect.key] = players
    lock.unlock()

    if player.volume != volume {
      player.volume = volume
    }
    player.play()
  }

  public func setVolume(_ volume: Float) {
    volumeSubject.updateValue { _ in clamp(volume, min: 0, max: 1) }
    userDefaults.set(volumeSubject.value, forKey: volumeKey)

    lock.lock()
    let players = pools.values.flatMap { $0 }
    lock.unlock()

    let applied = volumeSubject.value
    players.forEach { $0.volume = applied }
  }

  // MARK: - Private

  private let makePlayer: AudioPlayerFactory
  private let userDefaults: UserDefaults
  private let volumeKey: String
  private let volumeSubject: CurrentValueSubject<Float, Never>

  private let lock = NSLock()
  private var pools = [String: [AudioPlaying]]()
}
