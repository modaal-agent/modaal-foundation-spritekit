// Copyright (c) 2026 Modaal.dev
// Licensed under the MIT License. See LICENSE file for details.

@testable import ModaalSpriteKitSupport
import CoreGraphics
import Nimble
import Quick
import SpriteKit
import SwiftUI

final class SceneMetricsSpec: QuickSpec {
  static override func spec() {
    context("positions") {
      it("places unit points in a bottom-left-origin scene") {
        let sut = SceneMetrics(sceneSize: CGSize(width: 400, height: 800))

        expect(sut.position(at: .center)) == CGPoint(x: 200, y: 400)
        expect(sut.position(at: .bottomLeading)) == CGPoint(x: 0, y: 0)
        expect(sut.position(at: .topTrailing)) == CGPoint(x: 400, y: 800)
      }
      it("places unit points in a centre-origin scene") {
        let sut = SceneMetrics(
          sceneSize: CGSize(width: 400, height: 800),
          anchorPoint: CGPoint(x: 0.5, y: 0.5))

        expect(sut.position(at: .center)) == CGPoint(x: 0, y: 0)
        expect(sut.position(at: .bottomLeading)) == CGPoint(x: -200, y: -400)
        expect(sut.position(at: .topTrailing)) == CGPoint(x: 200, y: 400)
      }
      it("flips the y axis, because UnitPoint runs top-down") {
        let sut = SceneMetrics(sceneSize: CGSize(width: 400, height: 800))

        // `.top` is visually up, which is the *high* y in scene coordinates.
        expect(sut.position(at: .top).y) == 800
        expect(sut.position(at: .bottom).y) == 0
      }
    } // context("positions")

    context("safe area") {
      it("defaults to the whole scene") {
        let sut = SceneMetrics(sceneSize: CGSize(width: 400, height: 800))

        expect(sut.safeArea) == sut.frame
      }
      it("places unit points inside the safe area when given one") {
        let safeArea = CGRect(x: 0, y: 34, width: 400, height: 800 - 34 - 47)
        let sut = SceneMetrics(
          sceneSize: CGSize(width: 400, height: 800),
          safeArea: safeArea)

        expect(sut.safeAreaPosition(at: .top).y) == safeArea.maxY
        expect(sut.safeAreaPosition(at: .bottom).y) == safeArea.minY
        expect(sut.safeAreaPosition(at: .center)) == CGPoint(x: safeArea.midX, y: safeArea.midY)
      }
      it("differs from the full-scene position when chrome is present") {
        // The case the safe-area lookup exists for: a score label pinned to
        // `.top` of the scene sits under the notch, and the same label pinned
        // to `.top` of the safe area clears it.
        let safeArea = CGRect(x: 0, y: 34, width: 400, height: 800 - 34 - 47)
        let sut = SceneMetrics(
          sceneSize: CGSize(width: 400, height: 800),
          safeArea: safeArea)

        expect(sut.safeAreaPosition(at: .top).y) < sut.position(at: .top).y
      }
    } // context("safe area")

    context("init from a scene") {
      it("reads size and anchor point off the scene") {
        let scene = SKScene(size: CGSize(width: 200, height: 400))
        scene.anchorPoint = CGPoint(x: 0.5, y: 0.5)

        let sut = SceneMetrics(scene: scene)

        expect(sut.sceneSize) == CGSize(width: 200, height: 400)
        expect(sut.anchorPoint) == CGPoint(x: 0.5, y: 0.5)
      }
    } // context("init from a scene")
  }
}
