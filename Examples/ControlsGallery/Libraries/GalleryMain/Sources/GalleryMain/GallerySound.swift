// Copyright (c) 2026 Modaal.dev
// Licensed under the MIT License. See LICENSE file for details.

import Foundation
import ModaalSpriteKitSupport

/// The gallery's sound effects, and the one player that owns them.
///
/// The controls themselves are silent by design — no shipped control takes a
/// sound service, and none plays anything. A sound is a decision about the
/// screen, not about the control, so it belongs at the call site: the Buttons
/// page plays `tap` from a button's `action`, the Modal page plays `whoosh`
/// from the code that presents and dismisses the panel. This type is what
/// those call sites reach for.
///
/// `SoundEffectsPlaying.preload(_:)` builds each effect's player pool ahead of
/// the first play, so no file is decoded on a touch handler. A file that is
/// missing or unreadable yields no player and `play(_:)` returns silently —
/// which is why the screenshot tests, which construct every page, neither
/// fail nor make a noise.
enum GallerySound: String, SoundEffect, CaseIterable {

  /// A button press.
  case tap

  /// The modal panel sliding in, and out again.
  case whoosh

  /// The modal's confirming button, the one that commits.
  case confirm

  /// Where the file lives in this target's resource bundle.
  ///
  /// Falls back to a path that does not exist rather than trapping: a gallery
  /// missing a sound should still run its screens. `GalleryArtSpec` fails on
  /// the missing file first, so the fallback is never what ships.
  var url: URL {
    Bundle.module.url(
      forResource: rawValue, withExtension: "m4a", subdirectory: "Sounds")
      ?? URL(fileURLWithPath: "/nonexistent/\(rawValue).m4a")
  }

  /// Two players for the tap, so a fast second press starts on the free one
  /// instead of restarting the sounding note.
  var playerCount: Int { self == .tap ? 2 : 1 }
}

/// The gallery's single sound player, preloaded on first use.
///
/// One player for the whole app, because a pool per screen would decode the
/// same files again on every navigation. Reached through
/// `GallerySound.play(_:)` rather than directly, so no page holds it.
@MainActor
enum GalleryAudio {

  static func play(_ effect: GallerySound) {
    player.play(effect)
  }

  /// Built once, with every effect preloaded. `SoundEffectsPlayer` persists
  /// its volume in `UserDefaults`, so the gallery inherits whatever the user
  /// last set rather than resetting it at launch.
  private static let player: SoundEffectsPlaying = {
    let player = SoundEffectsPlayer()
    player.preload(GallerySound.allCases)
    return player
  }()
}
