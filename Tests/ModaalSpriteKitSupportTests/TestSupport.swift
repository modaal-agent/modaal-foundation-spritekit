// Copyright (c) 2026 Modaal.dev
// Licensed under the MIT License. See LICENSE file for details.

@testable import ModaalSpriteKitSupport
import Foundation

/// An `AudioPlaying` double whose "is it playing" state is set by the test
/// rather than by a decoder.
final class MockAudioPlayer: AudioPlaying {
  let url: URL

  var isPlaying = false
  var volume: Float = 0
  var numberOfLoops: Int = 0

  private(set) var prepareCount = 0
  private(set) var playCount = 0
  private(set) var pauseCount = 0
  private(set) var stopCount = 0

  init(url: URL) {
    self.url = url
  }

  @discardableResult
  func prepareToPlay() -> Bool {
    prepareCount += 1
    return true
  }

  @discardableResult
  func play() -> Bool {
    playCount += 1
    isPlaying = true
    return true
  }

  func pause() {
    pauseCount += 1
    isPlaying = false
  }

  func stop() {
    stopCount += 1
    isPlaying = false
  }
}

final class MockAudioSession: AudioSessionActivating {
  private(set) var activateCount = 0
  var activationError: Error?

  func activateAmbientPlayback() throws {
    activateCount += 1
    if let activationError {
      throw activationError
    }
  }
}

enum TestSound: String, CaseIterable, SoundEffect {
  case tap
  case score

  var url: URL {
    URL(fileURLWithPath: "/dev/null/\(rawValue).caf")
  }

  var playerCount: Int {
    self == .tap ? 3 : 1
  }
}

/// Spin the run loop until `condition` holds or the timeout elapses.
///
/// Used for the handful of SpriteKit APIs that call back asynchronously.
@discardableResult
func waitForCondition(timeout: TimeInterval = 5, _ condition: () -> Bool) -> Bool {
  let deadline = Date().addingTimeInterval(timeout)
  while !condition(), Date() < deadline {
    RunLoop.current.run(mode: .default, before: Date().addingTimeInterval(0.01))
  }
  return condition()
}

/// Volatile defaults, so a test never reads or writes the simulator's shared
/// suite.
func makeTestDefaults(function: String = #function) -> UserDefaults {
  let suite = "ModaalSpriteKitSupportTests.\(function).\(UUID().uuidString)"
  let defaults = UserDefaults(suiteName: suite)!
  defaults.removePersistentDomain(forName: suite)
  return defaults
}
