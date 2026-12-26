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
        // The case the class exists for: `fontNamed:` cannot resolve the
        // system font's private PostScript name and falls back to Times New
        // Roman, where `attributedText` takes the `UIFont` directly.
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

    context("multiline and truncation") {
      // `SKLabelNode`'s wrapping properties are documented against `text`, and
      // this class draws from `attributedText`, so these tests establish that
      // they still apply. Had they been ignored here, wrapping would have
      // needed a TextKit line-breaking pass instead.
      let sentence = "A long line of text that has to wrap when it is given a width"
      let font = UIFont.systemFont(ofSize: 16)
      let width: CGFloat = 120

      func makeSUT(_ text: String = sentence) -> ThemedLabel {
        ThemedLabel(text, font: font, color: .white)
      }

      it("wraps within preferredMaxLayoutWidth when numberOfLines is zero") {
        let single = makeSUT()
        let wrapped = makeSUT()

        wrapped.numberOfLines = 0
        wrapped.lineBreakMode = .byWordWrapping
        wrapped.preferredMaxLayoutWidth = width

        expect(wrapped.calculateAccumulatedFrame().width) <= width
        expect(wrapped.calculateAccumulatedFrame().height)
          > single.calculateAccumulatedFrame().height
      }
      it("truncates within the width from two lines up") {
        let truncated = makeSUT()

        truncated.numberOfLines = 2
        truncated.lineBreakMode = .byTruncatingTail
        truncated.preferredMaxLayoutWidth = width

        // A sentence that needs more lines than the limit allows: the tail is
        // dropped rather than the label growing to fit. Compared against the
        // fully wrapped label rather than against a pixel height, since line
        // height and leading are the font's business.
        let wrapped = makeSUT()
        wrapped.numberOfLines = 0
        wrapped.lineBreakMode = .byWordWrapping
        wrapped.preferredMaxLayoutWidth = width

        let frame = truncated.calculateAccumulatedFrame()
        expect(frame.width) <= width
        expect(frame.height) < wrapped.calculateAccumulatedFrame().height
        expect(frame.height) > makeSUT().calculateAccumulatedFrame().height
      }
      it("draws one line more than numberOfLines asks for") {
        // Counted from rendered pixels, because `calculateAccumulatedFrame()`
        // reports one line fewer than is drawn. The limit is off by one from
        // its name: `numberOfLines = 2` draws three lines, 3 draws four, and so
        // on, so a panel sized for the number a caller asked for overflows by
        // one line. To show k lines, ask for k - 1. Two lines is therefore
        // unreachable: 1 does not wrap (see below) and 2 draws three.
        //
        // The plain `SKLabelNode` below counts the same way, so this is
        // SpriteKit's behaviour rather than `ThemedLabel`'s, and it is
        // documented rather than worked around.
        for (limit, expected) in [(2, 3), (3, 4), (4, 5)] {
          let label = makeSUT()
          label.numberOfLines = limit
          label.lineBreakMode = .byTruncatingTail
          label.preferredMaxLayoutWidth = 100

          expect(renderedLineCount(of: label)).to(
            equal(expected), description: "numberOfLines = \(limit)")
        }

        let plain = SKLabelNode(text: sentence)
        plain.fontSize = font.pointSize
        plain.numberOfLines = 2
        plain.lineBreakMode = .byTruncatingTail
        plain.preferredMaxLayoutWidth = 100

        expect(renderedLineCount(of: plain)) == 3
      }
      it("does not break lines at all at numberOfLines = 1") {
        // At one line SpriteKit ignores `preferredMaxLayoutWidth` for *every*
        // line break mode, and logs nothing, so a one-line clamp renders at
        // full width and overflows its panel. The plain `SKLabelNode` beside
        // it behaves identically, so the fix is to shorten the string before
        // assigning it rather than to change this class.
        let themed = makeSUT()
        themed.numberOfLines = 1
        themed.lineBreakMode = .byTruncatingTail
        themed.preferredMaxLayoutWidth = width

        let plain = SKLabelNode(text: sentence)
        plain.fontSize = font.pointSize
        let plainUnbounded = plain.calculateAccumulatedFrame().width
        plain.numberOfLines = 1
        plain.lineBreakMode = .byTruncatingTail
        plain.preferredMaxLayoutWidth = width

        expect(themed.calculateAccumulatedFrame().width)
          == makeSUT().calculateAccumulatedFrame().width
        expect(plain.calculateAccumulatedFrame().width) == plainUnbounded
      }
      it("keeps the wrapping settings across a re-render") {
        // The owned properties rebuild `attributedText` from scratch, and the
        // wrapping settings are not part of it, so this asserts that a text
        // change leaves the label wrapped.
        let sut = makeSUT("short")
        sut.numberOfLines = 0
        sut.lineBreakMode = .byWordWrapping
        sut.preferredMaxLayoutWidth = width

        sut.displayText = sentence

        expect(sut.calculateAccumulatedFrame().width) <= width
      }
    } // context("multiline and truncation")

    context("accessibility") {
      // `SKLabelNode` answers these from `text`, which this class leaves empty.
      @MainActor
      func makeSUT(_ text: String = "Score: 12") -> ThemedLabel {
        ThemedLabel(text, font: .systemFont(ofSize: 17), color: .white)
      }

      it("reads as the text it shows") {
        let sut = makeSUT()

        expect(sut.isAccessibilityElement) == true
        expect(sut.accessibilityTraits) == .staticText
        expect(sut.accessibilityLabel) == "Score: 12"

        sut.displayText = "Score: 13"
        expect(sut.accessibilityLabel) == "Score: 13"
      }
      it("is no element while it shows nothing") {
        let sut = makeSUT("")
        expect(sut.isAccessibilityElement) == false

        sut.displayText = "Ready"
        expect(sut.isAccessibilityElement) == true
      }
      it("lets the caller say something else") {
        let sut = makeSUT("1/3")
        sut.accessibilityLabel = "Chapter one of three"
        expect(sut.accessibilityLabel) == "Chapter one of three"
      }
      it("stays out of the list when the caller calls it decoration") {
        let sut = makeSUT()
        sut.isAccessibilityElement = false

        sut.displayText = "Score: 13"

        expect(sut.isAccessibilityElement) == false
      }
      it("carries an automation identifier") {
        let sut = makeSUT()
        sut.accessibilityIdentifier = "game.score"
        expect(sut.accessibilityIdentifier) == "game.score"
      }
    } // context("accessibility")

    context("the inherited properties") {
      it("fontColor does not reach the drawn text — displayColor does") {
        // The label draws from `attributedText`, so `fontColor` is inert.
        // Pinned here because assigning it is a no-op that the compiler does
        // not report — the failure the class doc warns about.
        let sut = ThemedLabel("Score", font: .systemFont(ofSize: 17), color: .white)

        sut.fontColor = .red

        expect(drawnColor(of: sut)) == UIColor.white
      }
    } // context("the inherited properties")
  }
}
