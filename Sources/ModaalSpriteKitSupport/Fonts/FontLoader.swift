// Copyright (c) 2026 Modaal.dev
// Licensed under the MIT License. See LICENSE file for details.

import CoreText
import Foundation
import UIKit

/// Why a font could not be made available to the process.
public enum FontRegistrationError: Error {
  /// Core Text refused the file.
  case registrationFailed(url: URL, underlying: Error?)
  /// The bundle contains no font files matching the requested extensions.
  case noFontsFound(bundle: Bundle)
}

/// Makes fonts shipped inside a Swift package available at runtime.
///
/// Fonts in an app target are listed under `UIAppFonts` in `Info.plist` and
/// registered by the system at launch. A font inside an SPM resource bundle has
/// no such list, so it is never registered: `UIFont(name:size:)` returns `nil`
/// and `SKLabelNode` falls back to Helvetica without logging. Call
/// `registerFonts(in:extensions:)` at launch, before the first label is built.
///
/// sourcery: CreateMock
public protocol FontRegistering {
  /// Register specific font files.
  ///
  /// Throws on the first file Core Text rejects. A font that is already
  /// registered is treated as success — re-registration happens whenever a
  /// resource bundle is loaded twice, and it is not an error.
  func register(fontsAt urls: [URL]) throws

  /// Register every font in a bundle.
  ///
  /// Throws `noFontsFound` when the bundle holds no file with a matching
  /// extension. That is what a resource rule dropping the font files looks
  /// like, and the only other symptom is text rendered in the fallback
  /// typeface.
  func registerFonts(in bundle: Bundle, extensions: [String]) throws
}

public extension FontRegistering {
  func registerFonts(in bundle: Bundle) throws {
    try registerFonts(in: bundle, extensions: ["ttf", "otf"])
  }
}

public struct FontLoader: FontRegistering {
  public init() {}

  public func register(fontsAt urls: [URL]) throws {
    for url in urls {
      var error: Unmanaged<CFError>?
      guard !CTFontManagerRegisterFontsForURL(url as CFURL, .process, &error) else { continue }

      let cfError = error?.takeRetainedValue()
      // `alreadyRegistered` means the font is available, which is all the
      // caller asked for.
      if let cfError, CFErrorGetCode(cfError) == CTFontManagerError.alreadyRegistered.rawValue {
        continue
      }
      throw FontRegistrationError.registrationFailed(url: url, underlying: cfError)
    }
  }

  public func registerFonts(in bundle: Bundle, extensions: [String]) throws {
    let urls = extensions.flatMap { bundle.urls(forResourcesWithExtension: $0, subdirectory: nil) ?? [] }
    guard !urls.isEmpty else {
      throw FontRegistrationError.noFontsFound(bundle: bundle)
    }

    try register(fontsAt: urls)
  }
}
