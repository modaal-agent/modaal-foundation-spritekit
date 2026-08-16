// Copyright (c) 2026 Modaal.dev
// Licensed under the MIT License. See LICENSE file for details.

import Foundation
import SpriteKit

/// Gets texture atlases into GPU memory before anything tries to draw them.
///
/// The first use of a texture decodes and uploads it, on the frame that needs
/// it. For a sprite that appears mid-animation, that frame runs long and the
/// animation stutters. Preloading behind the splash gate moves the decode and
/// upload to a screen with nothing animating on it.
///
/// sourcery: CreateMock
public protocol TexturePreloading {
  /// Preload atlases by name, as they are named in the asset catalog.
  ///
  /// The completion runs on the main thread once every atlas is resident.
  /// Atlases that do not exist resolve to empty ones rather than failing — a
  /// misspelled name shows up as missing artwork, not as a stalled launch.
  func preload(atlasesNamed names: [String], completion: @escaping () -> Void)

  /// Preload already-constructed atlases.
  func preload(atlases: [SKTextureAtlas], completion: @escaping () -> Void)

  /// Preload loose textures that are not part of an atlas.
  func preload(textures: [SKTexture], completion: @escaping () -> Void)
}

public final class TextureAtlasPreloader: TexturePreloading {
  public init() {}

  public func preload(atlasesNamed names: [String], completion: @escaping () -> Void) {
    preload(atlases: names.map { SKTextureAtlas(named: $0) }, completion: completion)
  }

  public func preload(atlases: [SKTextureAtlas], completion: @escaping () -> Void) {
    guard !atlases.isEmpty else {
      finishOnMain(completion)
      return
    }

    SKTextureAtlas.preloadTextureAtlases(atlases) {
      finishOnMain(completion)
    }
  }

  public func preload(textures: [SKTexture], completion: @escaping () -> Void) {
    guard !textures.isEmpty else {
      finishOnMain(completion)
      return
    }

    SKTexture.preload(textures) {
      finishOnMain(completion)
    }
  }
}

/// SpriteKit calls preload completions on an internal queue. Callers are
/// resource workers that go on to touch scene state, so the hop to main
/// happens here rather than at every call site.
private func finishOnMain(_ completion: @escaping () -> Void) {
  if Thread.isMainThread {
    completion()
  } else {
    DispatchQueue.main.async(execute: completion)
  }
}
