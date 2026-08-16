# ModaalSpriteKitUtils

Geometry arithmetic, node search, offscreen rasterization and timing curves for
SpriteKit. No package dependencies — SpriteKit, CoreGraphics, UIKit and SwiftUI
only.

```swift
.product(name: "ModaalSpriteKitUtils", package: "modaal-foundation-spritekit")
```

## Coordinate arithmetic

Operators on `CGSize`, `CGPoint`, `CGVector` and `CGRect`, plus free
`clamp(_:min:max:)` and `lerp` for `CGFloat`, `CGPoint` and `CGSize`.

```swift
let center = scene.size * UnitPoint.center
let inset  = frame * 0.9
sprite.position = start + (end - start) * progress
```

Three conventions decide what is defined:

- **`CGSize` composes component-wise with `CGSize`, and with a scalar on both
  components.** `size * 2` scales both axes; `size * other` multiplies width by
  width and height by height.
- **`UnitPoint` multiplies a size or a point to take a normalized fraction of
  it.** `size * .center` is the middle of `size`, `size * .topTrailing` its
  corner. A scene can therefore lay out against a reference size rather than
  against hard-coded coordinates.
- **These are value operations on CoreGraphics types.** They take and return
  `CGSize`, `CGPoint`, `CGVector` and `CGRect`, and touch no node, so none of
  them can change SpriteKit state.

`CGPoint` additionally has `lengthSquared()`, `length()`, `normalized()`,
`distance(to:)` and `distanceSquared(to:)` — the squared forms answer "which is
closer?" and "within radius `r`?" (compare against `r * r`) without the square
root — and `isEqualRounded(to:)` for comparing positions that have been through
a transform.

## Node search

```swift
public extension SKNode {
  func searchNode(named name: String) -> SKNode?
  func searchNodes(named name: String) -> [SKNode]
}
```

Breadth-first search of the whole subtree. `SKNode.childNode(withName:)` matches
only direct children unless the name is written as a search path; these take a
plain name and find a node wherever it sits, so the call site does not have to
encode the node's depth.

`searchNode` returns the shallowest match — with two nodes of the same name at
different depths, the nearer one wins. `searchNodes` returns every match in
breadth-first order.

## Accessibility geometry

```swift
public extension SKNode {
  func screenRect(of rect: CGRect) -> CGRect?
}
```

The rect an `accessibilityFrame` wants: a rect in the node's own coordinates,
converted node → scene → view → screen. The scene-to-view step flips the y axis
and applies the scene's scale mode; doing that arithmetic by hand is correct
only for `.resizeFill` at anchor `(0.5, 0.5)` and silently wrong everywhere
else, which is why this goes through `convertPoint(toView:)`. Returns `nil`
when the node is not in a presented scene. The result is the axis-aligned
bounding box, since accessibility frames are axis-aligned even when the node is
rotated.

## Rasterization

```swift
public enum Renderer {
  public static let shared: SKView
  public static func texture(from node: SKNode) -> SKTexture?
  public static func texture(from node: SKNode, crop: CGRect) -> SKTexture?
}

public extension SKNode {
  func textureFromSelf(renderer: SKView = SKView()) -> SKTexture?
  func nodeFromOwnTexture(renderer: SKView = SKView()) -> SKSpriteNode
}

public extension SKTexture {
  func cropped(to size: CGSize, cornerRadius: CGFloat = 0) -> SKTexture?

  static func draw(
    size: CGSize,
    scale: CGFloat = SKTexture.defaultDrawingScale,
    draw: (_ bounds: CGRect, _ scale: CGFloat, _ context: CGContext) -> Void) -> SKTexture?

  static func from(
    _ image: UIImage,
    size: CGSize,
    scale: CGFloat = SKTexture.defaultDrawingScale) -> SKTexture?
}
```

Turning a node subtree into one texture needs an `SKView`, and allocating one
per call is wasteful when flattening a batch. `Renderer.shared` is a single
reusable offscreen view.

**Main thread only, and not on the animation path.** Rasterization is a
synchronous GPU round-trip. Treat it like image decoding: do it behind a loading
gate and cache the result.

`draw(size:scale:draw:)` takes the size in points and hands the closure the
*scaled* bounds, the scale and the `CGContext`, so drawing code works in pixels
without recomputing the conversion. It returns `nil` for a size that rounds down
to no pixels, and does not call the closure in that case.

`roundToHairline(_:displayScale:)` snaps a `CGFloat` or a `CGSize` to whole
pixels at a given display scale, so a computed line width lands on a pixel
boundary rather than being resampled across two.

## Timing curves

```swift
public enum SpriteKitTimingFunctions {
  public typealias Curve = @Sendable (Float) -> Float

  public static let easeLinear: Curve
  public static let easeInQuad, easeOutQuad, easeInOutQuad: Curve
  // …and the in/out/inOut triple for Cubic, Quart, Quint, Sine, Elastic,
  // Back and Bounce.
}

public extension SKAction {
  func withTimingMode(_ mode: SKActionTimingMode) -> SKAction
  func withTimingFunction(_ timingFunction: @escaping SKActionTimingFunction) -> SKAction
}
```

SpriteKit ships four timing modes (`linear`, `easeIn`, `easeOut`,
`easeInEaseOut`) and no way to pick a sharper or softer curve.
These are twenty-five named curves — the in/out/inOut triple for quadratic,
cubic, quartic, quintic, sine, elastic, back and bounce, plus `easeLinear` —
you assign with `withTimingFunction`. Each is a `Curve`, a `@Sendable`
refinement of `SKActionTimingFunction` that converts implicitly wherever the
SpriteKit type is expected.

**`withTimingMode` and `withTimingFunction` return a copy.** `timingMode` is a
mutable property on a reference type, so setting it on a shared action retimes
every other use of that same instance. Returning a copy also lets the timing be
applied inline, inside the `sequence` that uses it:

```swift
node.run(.sequence([
  .move(to: target, duration: 0.3).withTimingFunction(SpriteKitTimingFunctions.easeOutElastic),
  .fadeOut(withDuration: 0.2),
]))
```

The elastic and back curves leave the `0...1` range on purpose — that overshoot
is the effect (`easeOutBack` is the classic pop-in). The bounce curves stay
inside `0...1` but rebound off their resting value rather than increasing
monotonically. Every other curve stays inside the range and increases
monotonically, and the suite asserts each family's contract, along with every
curve starting at 0 and ending at 1.
