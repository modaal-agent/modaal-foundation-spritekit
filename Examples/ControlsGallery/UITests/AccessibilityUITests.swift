// Copyright (c) 2026 Modaal.dev
// Licensed under the MIT License. See LICENSE file for details.

import XCTest

/// What iOS finds when it reads the running gallery's elements.
///
/// The specs run in a test host without the accessibility runtime, where
/// nothing reads elements and nothing is kept. Here the UI test is the reader.
final class AccessibilityUITests: XCTestCase {

  private var app: XCUIApplication!

  override func setUp() {
    continueAfterFailure = false
    app = XCUIApplication()
    app.launchArguments = ["-ChecksLeftScenes", "YES"]
  }

  /// With `ChecksLeftScenes` the app stops itself when a scene is still in
  /// memory a second after it left the screen. A plain `SKView` fails here.
  func testASceneThatWasReadIsFreedOnceItHasLeft() {
    app.launch()
    let buttonsPage = app.buttons["gallery.home.buttons"]
    XCTAssertTrue(buttonsPage.waitForExistence(timeout: 30))
    // The whole tree, so that every element has been handed out.
    XCTAssertTrue(app.debugDescription.contains("gallery.home.modal"))

    buttonsPage.tap()
    // Reads nothing meanwhile. Reading the next scene releases what iOS kept of
    // the one before, and would hide a scene that is held.
    _ = XCTWaiter.wait(for: [expectation(description: "a pause")], timeout: 3)

    XCTAssertEqual(app.state, .runningForeground, "the app stopped; see its crash report")
    XCTAssertTrue(app.buttons["gallery.buttons.states"].waitForExistence(timeout: 10))
    XCTAssertFalse(buttonsPage.exists)
  }

  func testAnOpenPanelHidesWhatIsBehindIt() {
    app.launch()
    let modalPage = app.buttons["gallery.home.modal"]
    XCTAssertTrue(modalPage.waitForExistence(timeout: 30))
    modalPage.tap()

    XCTAssertTrue(app.buttons["gallery.modal.cancel"].waitForExistence(timeout: 10))
    XCTAssertTrue(app.staticTexts["Leave the level?"].exists)
    XCTAssertFalse(app.buttons["gallery.modal.back"].exists)
    XCTAssertFalse(app.buttons["gallery.modal.show"].exists)

    app.buttons["gallery.modal.cancel"].tap()

    XCTAssertTrue(app.buttons["gallery.modal.show"].waitForExistence(timeout: 10))
    XCTAssertTrue(app.staticTexts["You chose: Cancelled"].exists)
    XCTAssertFalse(app.buttons["gallery.modal.cancel"].exists)
  }

  /// The heading's class has no identifier of its own; the page gives it one in
  /// a block. It has a `name` too, which SpriteKit reads for a node that has no
  /// label.
  func testAHeadingIsFoundByItsIdentifierAndReadsAsItsText() throws {
    guard #available(iOS 17.0, *) else { throw XCTSkip("The block is available from iOS 17.") }
    app.launch()
    let labelsPage = app.buttons["gallery.home.labels"]
    XCTAssertTrue(labelsPage.waitForExistence(timeout: 30))
    labelsPage.tap()

    let heading = app.descendants(matching: .any)["gallery.labels.heading"]
    XCTAssertTrue(heading.waitForExistence(timeout: 10))
    XCTAssertEqual(heading.label, "LEVEL ONE")
  }
}
