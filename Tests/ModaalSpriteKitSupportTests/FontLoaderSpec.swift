// Copyright (c) 2026 Modaal.dev
// Licensed under the MIT License. See LICENSE file for details.

@testable import ModaalSpriteKitSupport
import Foundation
import Nimble
import Quick

final class FontLoaderSpec: QuickSpec {
  static override func spec() {
    context("register(fontsAt:)") {
      it("accepts an empty list") {
        expect { try FontLoader().register(fontsAt: []) }.toNot(throwError())
      }
      it("surfaces the failure instead of printing it") {
        // The behaviour this replaces: logging to the console and carrying on,
        // which ships the app with the fallback typeface and no failure any
        // build step can catch.
        let missing = URL(fileURLWithPath: "/dev/null/NotAFont.ttf")

        expect { try FontLoader().register(fontsAt: [missing]) }
          .to(throwError { error in
            guard case FontRegistrationError.registrationFailed(let url, _) = error else {
              fail("expected registrationFailed, got \(error)")
              return
            }
            expect(url) == missing
          })
      }
    } // context("register(fontsAt:)")

    context("registerFonts(in:)") {
      it("reports a bundle that ships no fonts") {
        // Catches a resource rule that dropped the font files. The only other
        // symptom is text rendered in the fallback typeface.
        let bundle = Bundle(for: FontLoaderSpec.self)

        expect { try FontLoader().registerFonts(in: bundle, extensions: ["nosuchextension"]) }
          .to(throwError { error in
            guard case FontRegistrationError.noFontsFound = error else {
              fail("expected noFontsFound, got \(error)")
              return
            }
          })
      }
    } // context("registerFonts(in:)")
  }
}
