// Copyright (c) 2026 Modaal.dev
// Licensed under the MIT License. See LICENSE file for details.

import AVFoundation
import Combine
import ModaalCombine
import Foundation
import ModaalSpriteKitUtils
import UIKit

/// Looping background music that pauses and resumes across the three ways iOS
/// takes the audio session away.
///
/// A track outlives the screen that started it, so it is playing when each of
/// these arrives:
///
/// - **Backgrounding.** Pause on `didEnterBackground`, resume on
///   `willEnterForeground`.
/// - **Interruptions.** A phone call pauses playback. When the interruption
///   ends, iOS reports whether resuming is appropriate in the
///   `shouldResume` option; this player checks the option rather than resuming
///   unconditionally, so it stays quiet after Siri or after another app has
///   taken the session.
/// - **Route changes.** Unplugging headphones routes the audio to the built-in
///   speaker, so `oldDeviceUnavailable` pauses and does not auto-resume.
///
/// Each of those sets its own pause reason, and playback only resumes once
/// every reason has cleared — otherwise unplugging headphones while
/// backgrounded resumes the music the moment the app returns.
///
/// Main-thread only; notification handlers hop to main themselves.
public final class BackgroundMusicPlayer: MusicPlaying {

  public var currentVolume: Float {
    volumeSubject.value
  }

  public var volumePublisher: AnyPublisher<Float, Never> {
    volumeSubject.eraseToAnyPublisher()
  }

  public var isPlaying: Bool {
    player?.isPlaying ?? false
  }

  /// - Parameters:
  ///   - makePlayer: How to build a player for a file URL.
  ///   - audioSession: The session to activate before playing.
  ///   - notificationCenter: Where lifecycle and session notifications come
  ///     from.
  ///   - userDefaults: Where the volume is persisted.
  ///   - volumeKey: The defaults key holding the volume.
  ///   - defaultVolume: Volume on first launch.
  public init(
    makePlayer: @escaping AudioPlayerFactory = makeAVAudioPlayer,
    audioSession: AudioSessionActivating = AmbientAudioSession(),
    notificationCenter: NotificationCenter = .default,
    userDefaults: UserDefaults = .standard,
    volumeKey: String = "BackgroundMusicPlayer.volume",
    defaultVolume: Float = 0.3) {
      self.makePlayer = makePlayer
      self.audioSession = audioSession
      self.notificationCenter = notificationCenter
      self.userDefaults = userDefaults
      self.volumeKey = volumeKey

      let stored = (userDefaults.object(forKey: volumeKey) as? Float) ?? defaultVolume
      volumeSubject = CurrentValueSubject(clamp(stored, min: 0, max: 1))

      observeLifecycle()
      observeAudioSession()
    }

  deinit {
    fadeTimer?.invalidate()
    observerTokens.forEach(notificationCenter.removeObserver)
  }

  // MARK: - MusicPlaying

  public func play(url: URL, loop: Bool, fadeIn: TimeInterval) {
    stop()

    // Activation fails when another app holds an exclusive session. The error
    // is discarded rather than propagated: the caller has no recovery for it,
    // and the rest of the game runs with the music silent.
    try? audioSession.activateAmbientPlayback()

    guard let player = try? makePlayer(url) else { return }

    self.player = player
    player.volume = fadeIn > 0 ? 0 : currentVolume
    player.numberOfLoops = loop ? -1 : 0
    player.prepareToPlay()
    player.play()

    guard fadeIn > 0 else { return }
    startFade(to: currentVolume, duration: fadeIn)
  }

  public func stop() {
    fadeTimer?.invalidate()
    fadeTimer = nil
    player?.stop()
    player = nil
    pauseReasons = []
  }

  public func setVolume(_ volume: Float) {
    volumeSubject.updateValue { _ in clamp(volume, min: 0, max: 1) }
    userDefaults.set(volumeSubject.value, forKey: volumeKey)

    // A volume set during a fade-in cancels the fade and takes effect at once,
    // rather than being overwritten by the fade's next step.
    fadeTimer?.invalidate()
    fadeTimer = nil
    player?.volume = volumeSubject.value
  }

  // MARK: - Pause reasons

  private struct PauseReason: OptionSet {
    let rawValue: Int
    static let background = PauseReason(rawValue: 1 << 0)
    static let interruption = PauseReason(rawValue: 1 << 1)
    static let routeChange = PauseReason(rawValue: 1 << 2)
  }

  private var pauseReasons: PauseReason = [] {
    didSet {
      guard pauseReasons != oldValue else { return }

      if pauseReasons.isEmpty {
        if !oldValue.isEmpty {
          try? audioSession.activateAmbientPlayback()
          player?.play()
        }
      } else if oldValue.isEmpty {
        player?.pause()
      }
    }
  }

  private func pause(for reason: PauseReason) {
    guard player != nil else { return }
    pauseReasons.insert(reason)
  }

  private func resume(from reason: PauseReason) {
    pauseReasons.remove(reason)
  }

  // MARK: - Notifications

  private func observeLifecycle() {
    observe(UIApplication.didEnterBackgroundNotification) { [weak self] _ in
      self?.pause(for: .background)
    }
    observe(UIApplication.willEnterForegroundNotification) { [weak self] _ in
      self?.resume(from: .background)
    }
  }

  private func observeAudioSession() {
    observe(AVAudioSession.interruptionNotification) { [weak self] notification in
      guard let self else { return }
      guard let raw = notification.userInfo?[AVAudioSessionInterruptionTypeKey] as? UInt,
            let type = AVAudioSession.InterruptionType(rawValue: raw) else { return }

      switch type {
      case .began:
        self.pause(for: .interruption)
      case .ended:
        let rawOptions = notification.userInfo?[AVAudioSessionInterruptionOptionKey] as? UInt ?? 0
        let options = AVAudioSession.InterruptionOptions(rawValue: rawOptions)
        // `.shouldResume` is absent when the interrupting audio is still
        // active — an ongoing call, Siri, another app that took the session —
        // so resuming without checking it plays the music over that audio.
        guard options.contains(.shouldResume) else { return }
        self.resume(from: .interruption)
      @unknown default:
        break
      }
    }

    observe(AVAudioSession.routeChangeNotification) { [weak self] notification in
      guard let self else { return }
      guard let raw = notification.userInfo?[AVAudioSessionRouteChangeReasonKey] as? UInt,
            let reason = AVAudioSession.RouteChangeReason(rawValue: raw) else { return }

      switch reason {
      case .oldDeviceUnavailable:
        // Headphones came out, and iOS has already switched the route to the
        // built-in speaker. This reason is never cleared automatically, so
        // playback resumes only on an explicit `play(url:loop:fadeIn:)`.
        self.pause(for: .routeChange)
      default:
        break
      }
    }
  }

  private func observe(_ name: Notification.Name, handler: @escaping (Notification) -> Void) {
    // `queue: nil` keeps delivery synchronous on the posting thread; the
    // handler hops to main itself, because session notifications are not
    // guaranteed to be posted there.
    let token = notificationCenter.addObserver(forName: name, object: nil, queue: nil) { notification in
      if Thread.isMainThread {
        handler(notification)
      } else {
        DispatchQueue.main.async { handler(notification) }
      }
    }
    observerTokens.append(token)
  }

  // MARK: - Fade

  private func startFade(to targetVolume: Float, duration: TimeInterval) {
    fadeTimer?.invalidate()

    let steps = 20
    let interval = duration / Double(steps)
    var step = 0

    fadeTimer = Timer.scheduledTimer(withTimeInterval: interval, repeats: true) { [weak self] timer in
      guard let self, let player = self.player else {
        timer.invalidate()
        return
      }

      step += 1
      player.volume = targetVolume * Float(step) / Float(steps)

      guard step >= steps else { return }
      timer.invalidate()
      self.fadeTimer = nil
    }
  }

  // MARK: - Private

  private let makePlayer: AudioPlayerFactory
  private let audioSession: AudioSessionActivating
  private let notificationCenter: NotificationCenter
  private let userDefaults: UserDefaults
  private let volumeKey: String
  private let volumeSubject: CurrentValueSubject<Float, Never>

  private var player: AudioPlaying?
  private var fadeTimer: Timer?
  private var observerTokens = [NSObjectProtocol]()
}
