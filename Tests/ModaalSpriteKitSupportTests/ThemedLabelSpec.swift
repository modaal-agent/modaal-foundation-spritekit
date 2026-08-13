// Copyright (c) 2026 Modaal.dev
// Licensed under the MIT License. See LICENSE file for details.

@testable import ModaalSpriteKitSupport
import Nimble
import Quick
import SpriteKit
import UIKit

final class ThemedLabelSpec: QuickSpec {
  static override func spec() {
    func attributes(of label: ThemedLabel) -> [NSAttributedString.Key: Any] {
      guard let text = label.attributedText, text.length > 0 else { return [:] }
      return text.attributes(at: 0, effectiveRange: nil)
    }

    func drawnFont(of label: ThemedLabel) -> UIFont? {
      attributes(of: label)[.font] as? UIFont
    }

    func drawnColor(of label: ThemedLabel) -> UIColor? {
      attributes(of: label)[.foregroundColor] as? UIColor
    }

    context("rendering") {
      it("draws from attributedText with the font it was given") {
        // The whole point of the class: `fontNamed:` would have fallen back
        // to Times New Roman for the system font; `attributedText` cannot.
        let font = UIFont.systemFont(ofSize: 17)
        let sut = ThemedLabel("Score", font: font, color: .white)

        expect(sut.attributedText?.string) == "Score"
        expect(drawnFont(of: sut)?.familyName) == font.familyName
        expect(drawnFont(of: sut)?.pointSize) == 17
        expect(drawnColor(of: sut)) == UIColor.white
      }
      it("centres both alignment modes") {
        let sut = ThemedLabel("Score", font: .systemFont(ofSize: 17), color: .white)
        expect(sut.horizontalAlignmentMode) == .center
        expect(sut.verticalAlignmentMode) == .center
      }
    } // context("rendering")

    context("the owned properties") {
      it("re-renders on a text change") {
        let sut = ThemedLabel("Score", font: .systemFont(ofSize: 17), color: .white)

        sut.displayText = "Score: 12"

        expect(sut.attributedText?.string) == "Score: 12"
      }
      it("re-renders on a size change, keeping the family") {
        let font = UIFont.systemFont(ofSize: 17)
        let sut = ThemedLabel("Score", font: font, color: .white)

        sut.pointSize = 34

        expect(drawnFont(of: sut)?.pointSize) == 34
        expect(drawnFont(of: sut)?.familyName) == font.familyName
      }
      it("re-renders on a colour change") {
        let sut = ThemedLabel("Score", font: .systemFont(ofSize: 17), color: .white)

        sut.displayColor = .red

        expect(drawnColor(of: sut)) == UIColor.red
      }
    } // context("the owned properties")

    context("the inherited properties") {
      it("fontColor does not reach the drawn text — displayColor does") {
        // The label draws from `attributedText`, so `fontColor` is inert.
        // Pinned here because it is a silent no-op with no compiler error —
        // exactly the failure the class doc warns about.
        let sut = ThemedLabel("Score", font: .systemFont(ofSize: 17), color: .white)

        sut.fontColor = .red

        expect(drawnColor(of: sut)) == UIColor.white
      }
    } // context("the inherited properties")
  }
}
