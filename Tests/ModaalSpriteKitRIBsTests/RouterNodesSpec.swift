// Copyright (c) 2026 Modaal.dev
// Licensed under the MIT License. See LICENSE file for details.

@testable import ModaalSpriteKitRIBs
import CombineRIBs
import Nimble
import Quick
import SpriteKit

final class RouterNodesSpec: QuickSpec {
  static override func spec() {
    context("attachNode") {
      it("attaches the RIB and parents its node") {
        let parentRouter = TestParentRouter()
        let host = SKNode()
        let child = TestNodeRouter()

        parentRouter.attachNode(child, in: host, at: CGPoint(x: 10, y: 20))

        expect(parentRouter.children).to(haveCount(1))
        expect(child.interactor.isActive) == true
        expect(child.node.skNode.parent) === host
        expect(child.node.skNode.position) == CGPoint(x: 10, y: 20)
      }
      it("activates the child before its node enters the tree") {
        // A node that starts running actions or receiving touches before its
        // interactor is active sends callbacks to an inactive interactor,
        // which discards them.
        let parentRouter = TestParentRouter()
        let child = TestNodeRouter()

        parentRouter.attachNode(child, in: SKNode())

        expect(child.hadParentWhenActivated) == false
      }
      it("defaults to the origin") {
        let parentRouter = TestParentRouter()
        let child = TestNodeRouter()

        parentRouter.attachNode(child, in: SKNode())

        expect(child.node.skNode.position) == CGPoint.zero
      }
      it("centers in a bottom-left-origin scene") {
        let parentRouter = TestParentRouter()
        let scene = SKScene(size: CGSize(width: 320, height: 480))
        scene.anchorPoint = .zero
        let child = TestNodeRouter()

        parentRouter.attachNode(child, centeredIn: scene)

        expect(child.node.skNode.position) == CGPoint(x: 160, y: 240)
      }
      it("centers in a centre-origin scene") {
        // This case is why the helper reads `anchorPoint`: hard-coding size/2
        // puts the node in the top-right quadrant of a centred scene.
        let parentRouter = TestParentRouter()
        let scene = SKScene(size: CGSize(width: 320, height: 480))
        scene.anchorPoint = CGPoint(x: 0.5, y: 0.5)
        let child = TestNodeRouter()

        parentRouter.attachNode(child, centeredIn: scene)

        expect(child.node.skNode.position) == CGPoint.zero
      }
    } // context("attachNode")

    context("detachNode") {
      it("removes the node and detaches the RIB") {
        let parentRouter = TestParentRouter()
        let host = SKNode()
        let child = TestNodeRouter()
        parentRouter.attachNode(child, in: host)

        parentRouter.detachNode(child)

        expect(parentRouter.children).to(beEmpty())
        expect(child.node.skNode.parent).to(beNil())
        expect(child.interactor.isActive) == false
      }
      it("keeps the RIB active until its surface is gone") {
        // Teardown callbacks fire from the node's removal path and still need
        // a live interactor to run on.
        let parentRouter = TestParentRouter()
        let child = TestNodeRouter()
        parentRouter.attachNode(child, in: SKNode())

        var wasActiveWhenNodeRemoved: Bool?
        let observer = SKNode()
        child.node.skNode.addChild(observer)

        parentRouter.detachNode(child) {
          wasActiveWhenNodeRemoved = child.interactor.willResignActiveCount == 1
        }

        expect(wasActiveWhenNodeRemoved) == true
        expect(observer.parent) === child.node.skNode
      }
      it("runs the completion after the node has left the tree") {
        let parentRouter = TestParentRouter()
        let child = TestNodeRouter()
        parentRouter.attachNode(child, in: SKNode())

        var parentAtCompletion: SKNode?
        parentRouter.detachNode(child) {
          parentAtCompletion = child.node.skNode.parent
        }

        expect(parentAtCompletion).to(beNil())
      }
    } // context("detachNode")

    context("firstChild(ofType:)") {
      it("finds the child of the requested type") {
        let parentRouter = TestParentRouter()
        let child = TestNodeRouter()
        parentRouter.attachNode(child, in: SKNode())

        expect(parentRouter.firstChild(ofType: TestNodeRouter.self)) === child
      }
      it("returns nil when no child matches") {
        let parentRouter = TestParentRouter()
        parentRouter.attachNode(OtherTestNodeRouter(), in: SKNode())

        expect(parentRouter.firstChild(ofType: TestNodeRouter.self)).to(beNil())
      }
      it("is not confused by a longer-lived sibling attached afterwards") {
        // The regression this replaces: `children.last as? TestNodeRouter`
        // reads whichever child is last, so attaching a second, longer-lived
        // child makes the lookup return nil with no error.
        let parentRouter = TestParentRouter()
        let target = TestNodeRouter()
        parentRouter.attachNode(target, in: SKNode())
        parentRouter.attachNode(OtherTestNodeRouter(), in: SKNode())

        expect(parentRouter.children.last as? TestNodeRouter).to(beNil())
        expect(parentRouter.firstChild(ofType: TestNodeRouter.self)) === target
      }
      it("matches on the routing protocol, not just the concrete type") {
        let parentRouter = TestParentRouter()
        let child = TestNodeRouter()
        parentRouter.attachNode(child, in: SKNode())

        expect(parentRouter.firstChild(ofType: (any NodeRouting).self)).toNot(beNil())
      }
    } // context("firstChild(ofType:)")
  }
}
