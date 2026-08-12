// Copyright (c) 2026 Modaal.dev
// Licensed under the MIT License. See LICENSE file for details.

@testable import ModaalSpriteKitUtils
import Nimble
import Quick
import SpriteKit

final class SKNodeExtensionsSpec: QuickSpec {
  static override func spec() {
    context("searchNode(named:)") {
      it("finds a direct child") {
        let root = SKNode()
        let child = SKNode()
        child.name = "target"
        root.addChild(child)

        expect(root.searchNode(named: "target")) === child
      }
      it("finds a deeply nested descendant") {
        let root = SKNode()
        var parent = root
        for _ in 0..<4 {
          let node = SKNode()
          parent.addChild(node)
          parent = node
        }
        let target = SKNode()
        target.name = "target"
        parent.addChild(target)

        expect(root.searchNode(named: "target")) === target
      }
      it("returns nil when nothing matches") {
        let root = SKNode()
        root.addChild(SKNode())

        expect(root.searchNode(named: "target")).to(beNil())
      }
      it("prefers the shallowest match") {
        // Breadth-first: a name reused deeper in the tree must not shadow the
        // one the caller can see from where they are.
        let root = SKNode()
        let shallow = SKNode()
        shallow.name = "target"
        let branch = SKNode()
        let deep = SKNode()
        deep.name = "target"
        branch.addChild(deep)
        root.addChild(branch)
        root.addChild(shallow)

        expect(root.searchNode(named: "target")) === shallow
      }
      it("does not match the receiver itself") {
        let root = SKNode()
        root.name = "target"

        expect(root.searchNode(named: "target")).to(beNil())
      }
      it("terminates on a wide tree") {
        // The search is iterative rather than recursive so a deep node graph
        // cannot blow the stack.
        let root = SKNode()
        var parent = root
        for _ in 0..<500 {
          let node = SKNode()
          parent.addChild(node)
          parent = node
        }

        expect(root.searchNode(named: "absent")).to(beNil())
      }
    } // context("searchNode(named:)")

    context("searchNodes(named:)") {
      it("returns every match") {
        let root = SKNode()
        let first = SKNode()
        first.name = "target"
        let branch = SKNode()
        let second = SKNode()
        second.name = "target"
        branch.addChild(second)
        root.addChild(first)
        root.addChild(branch)

        expect(root.searchNodes(named: "target")).to(haveCount(2))
      }
      it("returns an empty array when nothing matches") {
        expect(SKNode().searchNodes(named: "target")).to(beEmpty())
      }
    } // context("searchNodes(named:)")

    context("nodeFromOwnTexture()") {
      it("returns a sprite even when the subtree cannot be rasterized") {
        // An empty node has a zero-sized accumulated frame, so the render
        // fails; callers still get a node to position rather than an optional.
        expect(SKNode().nodeFromOwnTexture()).toNot(beNil())
      }
    } // context("nodeFromOwnTexture()")
  }
}
