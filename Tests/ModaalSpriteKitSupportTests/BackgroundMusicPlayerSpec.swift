// Copyright (c) 2026 Modaal.dev
// Licensed under the MIT License. See LICENSE file for details.

@testable import ModaalSpriteKitSupport
import AVFoundation
import Foundation
import Nimble
import Quick
import UIKit

final class BackgroundMusicPlayerSpec: QuickSpec {
  static override func spec() {
    let trackURL = URL(fileURLWithPath: "/dev/null/music.caf")

    func makeSUT(
      defaults: UserDefaults,
      defaultVolume: Float = 0.3) -> (BackgroundMusicPlayer, MockAudioSession, NotificationCenter, () -> MockAudioPlayer?) {
        var created: MockAudioPlayer?
        let session = MockAudioSession()
        let center = NotificationCenter()
        let sut = BackgroundMusicPlayer(
          makePlayer: { url in
            let player = MockAudioPlayer(url: url)
            created = player
            return player
          },
          audioSession: session,
          notificationCenter: center,
          userDefaults: defaults,
          volumeKey: "volume",
          defaultVolume: defaultVolume)
        return (sut, session, center, { created })
      }

    func interruption(_ type: AVAudioSession.InterruptionType, shouldResume: Bool = false) -> Notification {
      var userInfo: [AnyHashable: Any] = [AVAudioSessionInterruptionTypeKey: type.rawValue]
      if shouldResume {
        userInfo[AVAudioSessionInterruptionOptionKey] = AVAudioSession.InterruptionOptions.shouldResume.rawValue
      }
      return Notification(name: AVAudioSession.interruptionNotification, object: nil, userInfo: userInfo)
    }

    func routeChange(_ reason: AVAudioSession.RouteChangeReason) -> Notification {
      Notification(
        name: AVAudioSession.routeChangeNotification,
        object: nil,
        userInfo: [AVAudioSessionRouteChangeReasonKey: reason.rawValue])
    }

    context("play") {
      it("activates the session and starts the track") {
        let (sut, session, _, player) = makeSUT(defaults: makeTestDefaults())

        sut.play(url: trackURL)

        expect(session.activateCount) == 1
        expect(player()?.playCount) == 1
        expect(sut.isPlaying) == true
      }
      it("loops forever by default") {
        let (sut, _, _, player) = makeSUT(defaults: makeTestDefaults())

        sut.play(url: trackURL)

        expect(player()?.numberOfLoops) == -1
      }
      it("plays once when asked not to loop") {
        let (sut, _, _, player) = makeSUT(defaults: makeTestDefaults())

        sut.play(url: trackURL, loop: false, fadeIn: 0)

        expect(player()?.numberOfLoops) == 0
      }
      it("starts at the stored volume when not fading in") {
        let (sut, _, _, player) = makeSUT(defaults: makeTestDefaults(), defaultVolume: 0.42)

        sut.play(url: trackURL)

        expect(player()?.volume) == 0.42
      }
      it("starts silent when fading in") {
        let (sut, _, _, player) = makeSUT(defaults: makeTestDefaults(), defaultVolume: 0.42)

        sut.play(url: trackURL, loop: true, fadeIn: 5)

        expect(player()?.volume) == 0
      }
      it("plays even when the session cannot be activated") {
        // Another app may hold an exclusive session. Music is decoration; the
        // game keeps running without it.
        struct SessionUnavailable: Error {}
        let (sut, session, _, player) = makeSUT(defaults: makeTestDefaults())
        session.activationError = SessionUnavailable()

        sut.play(url: trackURL)

        expect(player()?.playCount) == 1
      }
      it("stops the previous track first") {
        let (sut, _, _, player) = makeSUT(defaults: makeTestDefaults())
        sut.play(url: trackURL)
        let first = player()

        sut.play(url: trackURL)

        expect(first?.stopCount) == 1
      }
    } // context("play")

    context("stop") {
      it("stops and releases the track") {
        let (sut, _, _, player) = makeSUT(defaults: makeTestDefaults())
        sut.play(url: trackURL)

        sut.stop()

        expect(player()?.stopCount) == 1
        expect(sut.isPlaying) == false
      }
    } // context("stop")

    context("backgrounding") {
      it("pauses on the way out and resumes on the way back") {
        let (sut, _, center, player) = makeSUT(defaults: makeTestDefaults())
        sut.play(url: trackURL)

        center.post(name: UIApplication.didEnterBackgroundNotification, object: nil)
        expect(player()?.pauseCount) == 1
        expect(sut.isPlaying) == false

        center.post(name: UIApplication.willEnterForegroundNotification, object: nil)
        expect(player()?.playCount) == 2
        expect(sut.isPlaying) == true
      }
      it("does nothing when no track is loaded") {
        let (_, _, center, player) = makeSUT(defaults: makeTestDefaults())

        center.post(name: UIApplication.didEnterBackgroundNotification, object: nil)
        center.post(name: UIApplication.willEnterForegroundNotification, object: nil)

        expect(player()).to(beNil())
      }
    } // context("backgrounding")

    context("interruptions") {
      it("pauses when an interruption begins") {
        let (sut, _, center, player) = makeSUT(defaults: makeTestDefaults())
        sut.play(url: trackURL)

        center.post(interruption(.began))

        expect(player()?.pauseCount) == 1
        expect(sut.isPlaying) == false
      }
      it("resumes when the system says resuming is appropriate") {
        let (sut, _, center, player) = makeSUT(defaults: makeTestDefaults())
        sut.play(url: trackURL)
        center.post(interruption(.began))

        center.post(interruption(.ended, shouldResume: true))

        expect(player()?.playCount) == 2
        expect(sut.isPlaying) == true
      }
      it("stays quiet when the system does not say to resume") {
        // Talking over the call the user just took is worse than silence.
        let (sut, _, center, player) = makeSUT(defaults: makeTestDefaults())
        sut.play(url: trackURL)
        center.post(interruption(.began))

        center.post(interruption(.ended, shouldResume: false))

        expect(player()?.playCount) == 1
        expect(sut.isPlaying) == false
      }
      it("re-activates the session before resuming") {
        // The interruption took the session away; playing without reclaiming
        // it is silent.
        let (sut, session, center, _) = makeSUT(defaults: makeTestDefaults())
        sut.play(url: trackURL)
        let baseline = session.activateCount
        center.post(interruption(.began))

        center.post(interruption(.ended, shouldResume: true))

        expect(session.activateCount) == baseline + 1
      }
      it("ignores a malformed notification") {
        let (sut, _, center, player) = makeSUT(defaults: makeTestDefaults())
        sut.play(url: trackURL)

        center.post(Notification(name: AVAudioSession.interruptionNotification, object: nil, userInfo: nil))

        expect(player()?.pauseCount) == 0
      }
    } // context("interruptions")

    context("route changes") {
      it("pauses when the output device goes away") {
        let (sut, _, center, player) = makeSUT(defaults: makeTestDefaults())
        sut.play(url: trackURL)

        center.post(routeChange(.oldDeviceUnavailable))

        expect(player()?.pauseCount) == 1
        expect(sut.isPlaying) == false
      }
      it("does not resume by itself") {
        // Headphones came out; the whole room hearing the game is exactly what
        // the user did not ask for.
        let (sut, _, center, player) = makeSUT(defaults: makeTestDefaults())
        sut.play(url: trackURL)
        center.post(routeChange(.oldDeviceUnavailable))

        center.post(routeChange(.newDeviceAvailable))

        expect(sut.isPlaying) == false
        expect(player()?.playCount) == 1
      }
      it("ignores unrelated route changes") {
        let (sut, _, center, player) = makeSUT(defaults: makeTestDefaults())
        sut.play(url: trackURL)

        center.post(routeChange(.categoryChange))

        expect(player()?.pauseCount) == 0
        expect(sut.isPlaying) == true
      }
    } // context("route changes")

    context("overlapping pause reasons") {
      it("stays paused until every reason clears") {
        // Unplugging headphones while backgrounded must not start the music
        // again the moment the app comes back.
        let (sut, _, center, player) = makeSUT(defaults: makeTestDefaults())
        sut.play(url: trackURL)

        center.post(name: UIApplication.didEnterBackgroundNotification, object: nil)
        center.post(interruption(.began))
        center.post(name: UIApplication.willEnterForegroundNotification, object: nil)

        expect(sut.isPlaying) == false
        expect(player()?.playCount) == 1

        center.post(interruption(.ended, shouldResume: true))

        expect(sut.isPlaying) == true
        expect(player()?.playCount) == 2
      }
      it("pauses only once for overlapping reasons") {
        let (sut, _, center, player) = makeSUT(defaults: makeTestDefaults())
        sut.play(url: trackURL)

        center.post(name: UIApplication.didEnterBackgroundNotification, object: nil)
        center.post(interruption(.began))

        expect(player()?.pauseCount) == 1
      }
      it("forgets its pause reasons when the track stops") {
        let (sut, _, center, _) = makeSUT(defaults: makeTestDefaults())
        sut.play(url: trackURL)
        center.post(interruption(.began))

        sut.stop()
        sut.play(url: trackURL)

        expect(sut.isPlaying) == true
      }
    } // context("overlapping pause reasons")

    context("volume") {
      it("restores, clamps, and persists") {
        let defaults = makeTestDefaults()
        let (sut, _, _, _) = makeSUT(defaults: defaults)

        sut.setVolume(3)

        expect(sut.currentVolume) == 1
        expect(defaults.object(forKey: "volume") as? Float) == 1
      }
      it("applies to the playing track") {
        let (sut, _, _, player) = makeSUT(defaults: makeTestDefaults())
        sut.play(url: trackURL)

        sut.setVolume(0.15)

        expect(player()?.volume) == 0.15
      }
      it("publishes changes") {
        let (sut, _, _, _) = makeSUT(defaults: makeTestDefaults(), defaultVolume: 0.3)
        var received = [Float]()
        let cancellable = sut.volumePublisher.sink { received.append($0) }

        sut.setVolume(0.6)

        expect(received) == [0.3, 0.6]
        cancellable.cancel()
      }
    } // context("volume")
  }
}
