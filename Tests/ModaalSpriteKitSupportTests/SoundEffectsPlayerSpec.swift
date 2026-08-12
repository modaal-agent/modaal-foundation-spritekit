// Copyright (c) 2026 Modaal.dev
// Licensed under the MIT License. See LICENSE file for details.

@testable import ModaalSpriteKitSupport
import Foundation
import Nimble
import Quick

final class SoundEffectsPlayerSpec: QuickSpec {
  static override func spec() {
    /// Builds a player whose pool contents the test can inspect.
    func makeSUT(
      defaults: UserDefaults,
      defaultVolume: Float = 0.5) -> (SoundEffectsPlayer, () -> [MockAudioPlayer]) {
        var created = [MockAudioPlayer]()
        let sut = SoundEffectsPlayer(
          makePlayer: { url in
            let player = MockAudioPlayer(url: url)
            created.append(player)
            return player
          },
          userDefaults: defaults,
          volumeKey: "volume",
          defaultVolume: defaultVolume)
        return (sut, { created })
      }

    context("preload") {
      it("builds one prepared player per requested copy") {
        let (sut, players) = makeSUT(defaults: makeTestDefaults())

        sut.preload(TestSound.allCases)

        expect(players()).to(haveCount(4))
        expect(players().allSatisfy { $0.prepareCount == 1 }) == true
      }
      it("applies the current volume to new players") {
        let (sut, players) = makeSUT(defaults: makeTestDefaults(), defaultVolume: 0.25)

        sut.preload([TestSound.score])

        expect(players().first?.volume) == 0.25
      }
      it("skips effects whose file cannot be loaded") {
        // A missing sound must not take the app down; the effect goes silent.
        struct LoadFailure: Error {}
        let sut = SoundEffectsPlayer(
          makePlayer: { _ in throw LoadFailure() },
          userDefaults: makeTestDefaults(),
          volumeKey: "volume")

        sut.preload(TestSound.allCases)

        expect { sut.play(TestSound.tap) }.toNot(throwAssertion())
      }
    } // context("preload")

    context("play") {
      it("plays a free player") {
        let (sut, players) = makeSUT(defaults: makeTestDefaults())
        sut.preload([TestSound.score])

        sut.play(TestSound.score)

        expect(players().first?.playCount) == 1
      }
      it("does nothing for an effect that was never preloaded") {
        let (sut, players) = makeSUT(defaults: makeTestDefaults())

        sut.play(TestSound.tap)

        expect(players()).to(beEmpty())
      }
      it("overlaps copies of the same effect") {
        let (sut, players) = makeSUT(defaults: makeTestDefaults())
        sut.preload([TestSound.tap])

        sut.play(TestSound.tap)
        sut.play(TestSound.tap)
        sut.play(TestSound.tap)

        expect(players().filter { $0.playCount == 1 }).to(haveCount(3))
      }
      it("drops the sound when every player in the pool is busy") {
        // Stealing a player mid-playback is more noticeable than a missing
        // repeat, so a full pool means silence.
        let (sut, players) = makeSUT(defaults: makeTestDefaults())
        sut.preload([TestSound.tap])
        (0..<3).forEach { _ in sut.play(TestSound.tap) }

        sut.play(TestSound.tap)

        expect(players().map(\.playCount)) == [1, 1, 1]
      }
      it("rotates the pool so a freed player is not immediately reused") {
        // The bug this pins: rotating a *copy* of the pool array and never
        // writing it back leaves the rotation a silent no-op, so playback
        // always falls back to the lowest-index free player and one player in
        // the pool takes every sound.
        let (sut, players) = makeSUT(defaults: makeTestDefaults())
        sut.preload([TestSound.tap])

        sut.play(TestSound.tap)
        let first = players().first { $0.playCount == 1 }
        first?.isPlaying = false

        sut.play(TestSound.tap)

        expect(first?.playCount) == 1
        expect(players().filter { $0.playCount == 1 }).to(haveCount(2))
      }
      it("sees effects preloaded after the first play") {
        let (sut, players) = makeSUT(defaults: makeTestDefaults())
        sut.play(TestSound.score)

        sut.preload([TestSound.score])
        sut.play(TestSound.score)

        expect(players().first?.playCount) == 1
      }
    } // context("play")

    context("volume") {
      it("restores the stored value") {
        let defaults = makeTestDefaults()
        defaults.set(Float(0.75), forKey: "volume")

        let (sut, _) = makeSUT(defaults: defaults)

        expect(sut.currentVolume) == 0.75
      }
      it("falls back to the default on first launch") {
        let (sut, _) = makeSUT(defaults: makeTestDefaults(), defaultVolume: 0.4)

        expect(sut.currentVolume) == 0.4
      }
      it("clamps out-of-range values") {
        let (sut, _) = makeSUT(defaults: makeTestDefaults())

        sut.setVolume(2)
        expect(sut.currentVolume) == 1

        sut.setVolume(-1)
        expect(sut.currentVolume) == 0
      }
      it("clamps a corrupt stored value") {
        let defaults = makeTestDefaults()
        defaults.set(Float(17), forKey: "volume")

        let (sut, _) = makeSUT(defaults: defaults)

        expect(sut.currentVolume) == 1
      }
      it("persists the change") {
        let defaults = makeTestDefaults()
        let (sut, _) = makeSUT(defaults: defaults)

        sut.setVolume(0.2)

        expect(defaults.object(forKey: "volume") as? Float) == 0.2
      }
      it("applies to already-loaded players") {
        let (sut, players) = makeSUT(defaults: makeTestDefaults())
        sut.preload(TestSound.allCases)

        sut.setVolume(0.1)

        expect(players().allSatisfy { $0.volume == 0.1 }) == true
      }
      it("publishes changes") {
        let (sut, _) = makeSUT(defaults: makeTestDefaults(), defaultVolume: 0.5)
        var received = [Float]()
        let cancellable = sut.volumePublisher.sink { received.append($0) }

        sut.setVolume(0.9)

        expect(received) == [0.5, 0.9]
        cancellable.cancel()
      }
    } // context("volume")
  }
}
