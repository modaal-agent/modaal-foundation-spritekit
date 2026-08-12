# ModaalSpriteKitRIBs

SpriteKit hosting for [CombineRIBs](https://github.com/modaal-agent/CombineRIBs):
a scene base class with a lifecycle publisher, a `UIViewController` that owns the
`SKView`, and the router operations for attaching child RIBs as scenes or as
nodes.

```swift
.product(name: "ModaalSpriteKitRIBs", package: "modaal-foundation-spritekit")
```

Depends on `ModaalSpriteKitUtils` and on CombineRIBs.

## The two RIB shapes

```swift
public protocol SceneRouting: Routing {
  var scene: SceneControllable { get }
}

public protocol NodeRouting: Routing {
  var node: NodeControllable { get }
}
```

Both are `Routing`, not `ViewableRouting`, and that is the design: a scene RIB
does not own a view controller and does not present itself. It exposes its
scene, and the **parent** router hands that scene to a `SceneNavigable`. Keeping
presentation in the parent is what lets a scene be swapped with a transition —
the child cannot know what it is transitioning from.

**`NodeRouting` is the shape to reach for by default.** Building a screen as a
node rather than a scene keeps it re-hostable: it can be dropped into a menu
scene today and into a different scene tomorrow without touching its interactor.

`SceneControllable` and `NodeControllable` are `AnyObject` protocols with a
single `skScene` / `skNode` requirement, defaulted for `SKScene` and `SKNode`,
so a scene or node conforms by declaration alone.

## Attaching children

```swift
public extension Router {
  func attachNode(_ child: NodeRouting, in parent: SKNode, at position: CGPoint = .zero)
  func attachNode(_ child: NodeRouting, centeredIn scene: SKScene)
  func detachNode(_ child: NodeRouting, completion: (() -> Void)? = nil)
}
```

The ordering in these is load-bearing:

- **Attach runs before the node enters the tree**, so the child's interactor is
  already active when its node starts running actions or receiving touches.
  Callbacks emitted during setup would otherwise land on an inactive interactor
  and be dropped.
- **Detach runs after the node leaves the tree**, so a teardown callback still
  has a live interactor to run on.
- **`detachNode` does not animate.** Slide-outs and fades belong in the
  interactor, which calls this from the animation's completion — that way the RIB
  outlives its own exit animation.
- `attachNode(_:centeredIn:)` honours the scene's `anchorPoint`, so it lands in
  the middle whether the origin is bottom-left or centred.

Set `zPosition` on the child's node before attaching, from one z-plane registry
rather than from a literal at the call site.

`firstChild(ofType:)` is the typed child lookup — use it instead of indexing into
`children`. Position-based lookup (`children.last as? SomeRouting`) reads
whichever child happens to be last, which stays correct right up until the router
gains a second, longer-lived child, and then silently returns the wrong RIB.
CombineRIBs offers `lastChild(typeOf:)` and `hasNoChild(typeOf:)` for the same
reason.

## `SceneNavigable` and `SceneNavigator`

```swift
public protocol SceneNavigable: AnyObject {
  var skView: SKView { get }
  func presentScene(_ scene: SceneControllable, transition: SKTransition?, completion: (() -> Void)?)
  func presentNode(_ node: NodeControllable, in parent: SKNode, position: CGPoint, completion: (() -> Void)?)
  func dismissNode(_ node: NodeControllable, completion: (() -> Void)?)
  func setShowsDebugStats(_ show: Bool)
}

open class SceneNavigator: UIViewController, SceneNavigable { … }
```

Routers depend on `SceneNavigable`, never on `SceneNavigator` or on `SKView`
directly, so a RIB can be tested against a double and re-hosted in a different
container.

**`presentScene`'s completion runs when the outgoing scene has actually left the
view** — after the transition finishes, not when it starts. Detach the outgoing
RIB there and nowhere else: detaching before the transition ends tears down the
scene mid-animation, and the transition renders the teardown.

Protocol requirements cannot carry default arguments, so the common call shapes
are declared as separate arities in an extension (`presentScene(_:)`,
`presentScene(_:transition:)`, `presentNode(_:in:position:)`,
`dismissNode(_:)`). One witness, several call shapes.

## `BaseScene`

```swift
public enum SceneLifecycleEvent: Equatable { … }

open class BaseScene: SKScene {
  public var lifecycle: AnyPublisher<SceneLifecycleEvent, Never> { get }
  public private(set) var isPresented: Bool
  public private(set) var safeAreaInsets: UIEdgeInsets
  public var safeAreaInsetsPublisher: AnyPublisher<UIEdgeInsets, Never> { get }
  public var safeAreaFrame: CGRect { get }

  open func sceneDidMove(to view: SKView)
  open func sceneWillMove(from view: SKView)
  open func layoutScene()

  public func updateSafeAreaInsets(_ insets: UIEdgeInsets)
}
```

Subclass this rather than `SKScene`. It closes three holes:

- **Lifecycle a presenter can observe.** `didMove(to:)` and `willMove(from:)` are
  `final` and republished as `lifecycle`. A subclass that overrode them and
  forgot `super` would break the presenting router's transition completion — and
  leak the outgoing RIB, because the parent detaches in that completion.
  Override `sceneDidMove(to:)` / `sceneWillMove(from:)`; there is no `super` to
  forget. `.willMoveFromView` is sent last, after `super.willMove(from:)`,
  because subscribers use it to detach the RIB that owns the scene.
- **Layout that is safe to re-run.** `didChangeSize(_:)` is `final` and routed to
  `layoutScene()`, which runs on every size change, every safe-area change, and
  once after presentation. **It must be idempotent: position nodes there, do not
  build them there.** Building in a size-change hook accumulates a fresh copy of
  the whole node tree on every rotation. Build in `sceneDidMove(to:)` or lazily.
- **Safe areas**, below.

All members are main-thread only, like the rest of SpriteKit.

`safeAreaInsets` is pushed in by `SceneNavigator` from
`viewSafeAreaInsetsDidChange`, because `SKScene` has no safe-area of its own.
`safeAreaFrame` is the scene rect with those insets applied, in scene
coordinates — lay tappable content out against it, not against `frame`.
