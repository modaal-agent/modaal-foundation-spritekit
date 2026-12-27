# ModaalSpriteKitUtils

Geometry arithmetic, node search, an `SKView` for VoiceOver and UI tests,
offscreen rasterization and timing curves for SpriteKit. No package dependencies
— SpriteKit, CoreGraphics, UIKit and SwiftUI only.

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

## `AccessibleSKView`

```swift
open class AccessibleSKView: SKView {
  open override var accessibilityElements: [Any]? { get set }
  public func accessibilityElement(for node: SKNode) -> UIAccessibilityElement

  @available(iOS 18.0, *)
  open override func accessibilityHitTest(_ point: CGPoint, event: UIEvent?) -> Any?
}

public extension SKNode {
  var accessibilityStandIn: UIAccessibilityElement? { get }
}
```

An `SKView` that tells VoiceOver and UI tests what a player can use. Present
scenes in it instead of in a plain `SKView`. `SceneNavigator` in
`ModaalSpriteKitRIBs` already does; SwiftUI's `SpriteView` makes its own view, so
host this one through a `UIViewRepresentable`.

A plain `SKView` hands iOS the scene and every node in it, most of them as groups
without a name. iOS keeps a strong reference to each object it was handed until
the elements are read again. A scene that VoiceOver or a UI test has read
therefore stays in memory after the next one is presented, and a leak check that
runs meanwhile, such as the one in CombineRIBs, stops a Debug build.

`AccessibleSKView` hands out stand-in `UIAccessibilityElement`s that hold their
node weakly. Its list has:

- **Every node with `isAccessibilityElement`**, in rows from top to bottom, each
  row from its leading edge. A node inside such a node is part of it, so a
  button's title is not listed beside the button.
- **What a node was given, where it has `accessibilityElements`**, in that order
  and in place of what its children would add.
- **Nothing that is hidden.** A hidden node and a node at alpha 0 are left out
  with everything inside them.
- **Only the panel, while a modal one is up.** While a visible node has
  `accessibilityViewIsModal`, only the elements inside it are listed; with
  several, the one drawn on top counts. `ModalOverlayNode` sets it. A plain
  `SKView` does not honour the property.
- **The view's visible subviews**, such as `TextInputNode`'s field.

The list is made on every read, so it always matches the scene.

**To set the order yourself**, where the rows give the wrong one, assign
`accessibilityElements` to the scene, or to the node around the part in question.
A list may name nodes, groups of nodes, subviews and elements of your own; a node
in it that is hidden or has left the scene is skipped. **To keep a visible group
out**, give it an empty list. `accessibilityElementsHidden` does that only as an
override in the node's class: SpriteKit answers the property itself once the
elements are read, so an assigned value is lost.

```swift
scene.accessibilityElements = [title, board, playButton, settingsButton]
confetti.accessibilityElements = []
```

A list assigned to the view itself replaces all of this, and stays when another
scene is presented, until you assign `nil`.

**A stand-in passes on what its node says** at that moment: label, value, hint,
traits, identifier, frame, path, actions and the other properties that describe an
element. A class that overrides `accessibilityLabel` is asked on every read, also
where a label was assigned to the node before. A bare `SKNode` has no size, so its
stand-in takes the rect around its children. VoiceOver's gestures go to the node. As
for any element, the custom actions and rotors of the nodes around it are offered
too, and an escape, a magic tap or a scroll is passed on to those nodes until one
handles it. What describes a container (`accessibilityContainerType`,
`accessibilityNavigationStyle`) and the drag and drop descriptors are not passed on.

`Button`, `Slider`, `CheckboxNode`, `ProgressBarNode` and `ThemedLabel` in
`ModaalSpriteKitSupport` are elements by themselves; give each control an
`accessibilityLabel` and an `accessibilityIdentifier`. For a node of your own:

```swift
playfield.isAccessibilityElement = true
playfield.accessibilityLabel = "Playfield"
playfield.accessibilityTraits = .allowsDirectInteraction  // touches reach the game
playfield.accessibilityIdentifierBlock = { "game.playfield" }  // from iOS 17
```

`SKNode` does not adopt `UIAccessibilityIdentification`, so before iOS 17 only a
subclass that does can have an identifier. SpriteKit fills in the rest once the
elements are read:

- **A node without a label reads as its `name`.** Give every element a label.
- **An `SKLabelNode` with a `text` is an element that reads it**, whatever
  `isAccessibilityElement` was assigned, and one with only an `attributedText` is
  none. Override the property and the label in a subclass, or use `ThemedLabel`.

From iOS 18, VoiceOver finds the element that is drawn on top under a finger, and
so does a UI test that taps one. UIKit's own rule takes the first element of the
list that contains the point, which in a game is often the playfield rather than
the button in front of it.

**Say when the elements change.** VoiceOver looks at the list again only when it
is told to: post `.layoutChanged` when controls come or go, and `.screenChanged`
when another scene is up. To move VoiceOver to a control, pass the control's
stand-in:

```swift
UIAccessibility.post(
  notification: .layoutChanged,
  argument: retryButton.accessibilityStandIn)
```

iOS knows the stand-in, not the node. Give it as the target of a custom rotor's
result as well, compare it with `UIAccessibility.focusedElement(using:)`, and ask
it for `accessibilityElementIsFocused()`. It is `nil` while the node is in no
scene that an `AccessibleSKView` presents.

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
