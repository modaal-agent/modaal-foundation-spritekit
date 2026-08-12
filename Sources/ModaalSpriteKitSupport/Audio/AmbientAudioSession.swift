// Copyright (c) 2026 Modaal.dev
// Licensed under the MIT License. See LICENSE file for details.

import AVFoundation
import Foundation

/// `AudioSessionActivating` over the real `AVAudioSession` singleton.
public final class AmbientAudioSession: AudioSessionActivating {
  public init() {}

  public func activateAmbientPlayback() throws {
    let session = AVAudioSession.sharedInstance()
    try session.setCategory(.ambient, mode: .default, options: [.mixWithOthers])
    try session.setActive(true)
  }
}
