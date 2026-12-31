# ModaalSpriteKitSupport

A texture-atlas loader that reads from any bundle, a game audio pair (music and
effects), the touchable `Button` and `Slider` controls, scene layout metrics,
and font registration with a `ThemedLabel` that renders the font it was given.

```swift
.product(name: "ModaalSpriteKitSupport", package: "modaal-foundation-spritekit")
```

Depends on `ModaalSpriteKitUtils` and on `ModaalCombine` from
[modaal-foundation-core](https://github.com/modaal-agent/modaal-foundation-core).

## Texture atlases

```swift
public struct AtlasDescriptor: Sendable {
  public init(name: String, bundle: Bundle, subdirectory: String? = "Atlases")
}

public protocol TextureAtlasLoading {
  func loadAtlas(_ descriptor: AtlasDescriptor) throws -> LoadedAtlas
}

public protocol LoadedAtlas: AnyObject, Sendable {
  var name: String { get }
  var textureNames: Set<String> { get }
  var pageTextures: [SKTexture] { get }
  func spriteNode(for name: String) -> AtlasSpriteNode?
  func texture(named name: String) -> SKTexture?
  func frame(for name: String) -> AtlasFrame?
}
```

**`AtlasDescriptor` takes the bundle, which is what `SKTextureAtlas(named:)`
cannot do.** That initializer resolves against `Bundle.main` and has no
bundle-taking overload, so an atlas compiled into a Swift package's resource
bundle is never found: the atlas comes back empty and every sprite draws as a
red X. With the bundle in the descriptor, artwork can live in `.module` beside
the code that uses it.

The format is a TexturePacker export: `<Name>.<page>.json` name maps, numbered
from 1, next to the page files they name. A page is a **PVR v3 container,
premultiplied, sRGB**, in one of the forms below — anything else throws rather
than drawing wrong.

| Page file | Its pixels | Drawn |
| --- | --- | --- |
| `<Name>.<page>.pvr.lzfse` | RGBA8888, packed with LZFSE | as the artwork is |
| `<Name>.<page>.pvr.lzfse` | ASTC 4×4 blocks, packed with LZFSE | close to the artwork |
| `<Name>.<page>.pvr` | either of the two, not packed | the same |

The form decides how large the app is and how long a page takes to load. It does
not change what a loaded page costs: SpriteKit keeps width × height × 4 bytes of
it in every form. While a packed page loads, its unpacked pixels need that much
once more; the loader gives it back before it takes the next page.

[`atlaspack`](https://github.com/modaal-agent/atlaspack) writes packed pages from
its version 0.2.0 on. Such a page is one LZFSE stream, and the stream's first
block is an uncompressed one that holds the container's header and nothing else:
the loader checks the header before it unpacks the pixels. Apple's
`compression_tool -decode -a lzfse` gives back the `.pvr`. A page that
`compression_tool -encode` packed is refused, because its header is packed with
the pixels.

```swift
let atlas = try TextureAtlasLoader().loadAtlas(
  AtlasDescriptor(name: "Sprites", bundle: .module))

scene.addChild(atlas.spriteNode(for: "hero_idle")!)
preloader.preload(textures: atlas.pageTextures) { /* splash gate opens */ }
```

### `spriteNode(for:)` is the primary accessor

```swift
public final class AtlasSpriteNode: SKNode {
  public let logicalSize: CGSize
  public let spriteName: String
  public let imageNode: SKSpriteNode

  public func tint(_ color: SKColor, blend: CGFloat = 1) -> AtlasSpriteNode
  public func resize(to size: CGSize) -> AtlasSpriteNode
}
```

`SKTexture(rect:in:)` slices axis-aligned rects only. SpriteKit exposes no
rotated variant and no texture-coordinate hook, so a **rotated** sprite cannot be
handed back as an `SKTexture` without un-rotating its pixels — which would give
each rotated sprite its own texture, break batching, and pay for the page twice.

So a vended sprite is a *node* of the sprite's authored size, with rotation and
trim applied to `imageNode` one level down. Setting `zRotation`, `position` or
`xScale` on the returned node composes normally; the packer's ∓90° is not on it.

`texture(named:)` is the cheap path and returns `nil` for a rotated or trimmed
sprite rather than a wrong image. Both accessors read the same table, so the
choice is per sprite, not per atlas. There are `RawRepresentable` overloads of
all three accessors, so a `String`-backed enum of sprite names works directly.

### Errors name the file and the fix

`TextureAtlasError` is thrown rather than fatal, so a game with missing sprites
can show an error screen or fall back to placeholder art; a `fatalError` in the
loader would leave it stuck on its splash screen. Each case names the file,
sprite or setting at fault: `atlasNotFound`, `unreadable`, `malformedMap`,
`unsupportedPage`, `pageSizeMismatch`, `frameOutOfBounds`, `duplicateName`,
`unsupportedPivot`, `unsupportedPageColor`. Its `description` says what to check.

### Preloading

```swift
public protocol TexturePreloading {
  func preload(atlasesNamed names: [String], completion: @escaping () -> Void)
  func preload(atlases: [SKTextureAtlas], completion: @escaping () -> Void)
  func preload(textures: [SKTexture], completion: @escaping () -> Void)
}
```

`TextureAtlasPreloader` implements it. Hand it `LoadedAtlas.pageTextures` so the
GPU upload is paid behind the splash rather than on the frame that first draws a
sprite.

### The fixture is generated, not hand-authored

The atlas the suite reads is checked in under
`Tests/ModaalSpriteKitSupportTests/Fixtures`, but it comes from
[`Scripts/make-atlas-fixture.py`](../Scripts/make-atlas-fixture.py). The tests
assert that a vended sprite renders **byte-identical** to its source PNG, which
holds only if a reader can check the fixture's geometry: a hand-authored binary
blob would agree with whatever the loader does, correct or not. The script's
docstring lists which property of the fixture each test depends on.

Gallery: `Examples/ControlsGallery` loads every sprite it draws from one packed
atlas through `TextureAtlasLoader`. Its
[`Scripts/pack-atlases.sh`](../Examples/ControlsGallery/Scripts/pack-atlases.sh)
is a worked example of the whole path — source PNGs outside the build tree,
`atlaspack` producing the committed page, name map and sprite enum.

## Audio

Music and effects are separate protocols because they are separate problems:
effects are many, short and overlapping; music is one, long, and has to survive
interruptions, backgrounding and a headphone unplug.

```swift
public protocol MusicPlaying: AnyObject {
  var currentVolume: Float { get }
  var volumePublisher: AnyPublisher<Float, Never> { get }
  var isPlaying: Bool { get }
  func play(url: URL, loop: Bool, fadeIn: TimeInterval)
  func stop()
  func setVolume(_ volume: Float)
}

public protocol SoundEffectsPlaying: AnyObject {
  var currentVolume: Float { get }
  var volumePublisher: AnyPublisher<Float, Never> { get }
  func preload(_ effects: [any SoundEffect])
  func play(_ effect: any SoundEffect)
  func setVolume(_ volume: Float)
}
```

`BackgroundMusicPlayer` and `SoundEffectsPlayer` implement them. Both persist
their volume to `UserDefaults` and publish it, so a settings screen reflects the
stored value without holding it itself. Every collaborator is injected —
`makePlayer`, `audioSession`, `notificationCenter`, `userDefaults` — so a suite
never touches the process-wide `AVAudioSession`.

```swift
enum GameSound: String, CaseIterable, SoundEffect {
  case tap, score

  var url: URL { Bundle.module.url(forResource: rawValue, withExtension: "caf")! }
  var playerCount: Int { self == .tap ? 4 : 1 }
}

effects.preload(GameSound.allCases)
effects.play(GameSound.tap)
```

- **`playerCount` is how many `AVAudioPlayer`s the effect gets.** One player can
  only be playing once, so a tap sound fired again before it finishes needs a
  second. Each player decodes the file and holds it in memory, so the count is
  both the overlap limit and the memory cost.
- **A play with no free player is dropped, not stolen.** The alternative —
  restarting the player that is furthest along — cuts a sound off mid-playback,
  which is audible where a missing repeat is not.
- **Effects that fail to load are skipped.** `play(_:)` returns without doing
  anything rather than trapping.
- **`AmbientAudioSession` uses the ambient category** — mixes with other apps'
  audio and honours the ringer switch. A game that must be heard over the silent
  switch wants `.playback` instead, which is a product decision, so it is a
  different `AudioSessionActivating` rather than a flag.

Gallery: `Examples/ControlsGallery` keeps its three effects and the one
preloaded player in `GallerySound.swift`, and plays them from the pages — a
button's `action` on the Buttons screen, the present/dismiss calls on the Modal
screen, and a tenth-crossing on the Slider & Progress screen. No control plays
anything itself: which press deserves a sound is a decision about the screen,
so it is made at the call site.

## `Button`

```swift
public final class Button: SKSpriteNode, UIAccessibilityIdentification {
  public enum State { case normal, highlighted, disabled }
  public enum ResizeMode: Equatable { … }

  public var action: (() -> Void)?
  public var touchBounds: CGRect?
  public var backgroundShadow: SKSpriteNode?
  public var hidesShadowOnHighlighted: Bool
  public var resizeMode: ResizeMode
  public var animationDuration: TimeInterval
  public private(set) var state: State
  public var statePublisher: AnyPublisher<State, Never> { get }
  public var isEnabled: Bool
  public var accessibilityIdentifier: String?

  public init(texture: SKTexture?, size: CGSize, action: (() -> Void)? = nil)
  public func setTexture(_ texture: SKTexture?, forState state: State)
  public func setContentSize(_ size: CGSize)
}
```

A touch-handling sprite with per-state textures and a state publisher. Set
`touchBounds` to accept touches outside the sprite's own frame — the usual case
is a small glyph that needs a finger-sized target. The area is a clear node inside
the button, at the button's own depth: `calculateAccumulatedFrame()` includes it,
and a touch on it is the button's also where another control is drawn beneath.
`Slider` and `CheckboxNode` work the same way.

The button registers itself with VoiceOver and UI automation: it is an
accessibility element with the `.button` trait, its `accessibilityFrame` is the
touch area converted to screen coordinates on every read, and disabling it
removes it and the title inside it from the accessibility tree (and posts
`.layoutChanged`, because the element list is cached). Present the scene in an
[`AccessibleSKView`](ModaalSpriteKitUtils.md#accessibleskview), which lists the
button once, without its title beside it. Supply the two things only the caller
knows:
`accessibilityLabel` — the localized name VoiceOver reads — and
`accessibilityIdentifier` — the stable automation handle that survives copy
edits and localization.

Gallery: `Examples/ControlsGallery`, Buttons screen — one button per thing the
type does that a `touchesEnded`-only implementation does not: a pressed texture
with a press scale, `touchBounds` widened past the artwork and outlined so the
difference is visible, and a disabled texture on a button that leaves the
accessibility tree while disabled.

## `Slider`

```swift
public final class Slider: SKSpriteNode, UIAccessibilityIdentification {
  public enum State { case normal, dragging, disabled }

  public struct Fill {
    public init(texture: SKTexture, capInsets: UIEdgeInsets, inset: CGFloat = 0)
  }

  public var touchBounds: CGRect?
  public private(set) var state: State
  public var isEnabled: Bool
  public var value: CGFloat { get }
  public var valuePublisher: AnyPublisher<CGFloat, Never> { get }
  public var accessibilityIdentifier: String?

  public init(
    size: CGSize,
    trackHeight: CGFloat,
    thumbDiameter: CGFloat,
    trackColor: UIColor,
    fillColor: UIColor,
    thumbColor: UIColor,
    value: CGFloat = 0)
  public init(
    size: CGSize,
    trackTexture: SKTexture,
    trackCapInsets: UIEdgeInsets,
    trackHeight: CGFloat,
    fill: Fill? = nil,
    thumbTexture: SKTexture,
    thumbSize: CGSize,
    value: CGFloat = 0)
  public func setValue(_ newValue: CGFloat, notify: Bool = false)
  public func setContentSize(_ newSize: CGSize, trackHeight: CGFloat, thumbDiameter: CGFloat)
  public func setContentSize(_ newSize: CGSize, trackHeight: CGFloat, thumbSize: CGSize)
}
```

A continuous `0...1` control. The drag is tracked by touch identity, tapping
anywhere on the strip jumps the thumb there and begins the drag, the value emits
**during** the drag rather than on release, the node's whole `size` is the touch
target rather than the drawn track's `trackHeight`, and a cancelled touch
releases the thumb rather than leaving it stuck.

It draws itself either from three colours or from artwork, and only the drawing
differs: the touches, the value, the publisher and the accessibility are the
same code either way. Pick the colour initialiser for a control the app's theme
tints, the texture one for a control the art directs.

The textured track and fill are each a `NineSliceNode`, so a strip authored once
stretches to whatever width the layout gives it with its ends intact, and the
fill is revealed by a crop mask for the reason `ProgressBarNode` gives — scaling
the fill sprite to the value would squash its left cap as the slider empties.
Both backings fill up to the thumb's **centre**, so the filled part meets the
thumb rather than trailing it by half a thumb at the top of the range.

`Fill` is optional and its three values travel together, because slider artwork
usually ships as a track and a thumb with no filled state to draw. Its `inset`
applies to the track's height as well as its length, so the fill re-derives its
own size when a layout pass changes `trackHeight`.

`thumbSize` rather than a diameter: the travel is inset by the thumb's **width**
so it never hangs off either end, and artwork is often not square. The
`thumbDiameter` overloads are the square case spelled shorter.

`setValue` defaults to `notify: false`, so a settings panel can seed the thumb
from stored state without the change echoing back into the service that stored
it. `valuePublisher` replays the current value on subscribe.

VoiceOver treats it as `.adjustable`: one swipe moves 10% of the range, the
value reads as a percentage until you assign one, and the reported frame is the
whole touch strip. As with `Button`, set `accessibilityLabel` and
`accessibilityIdentifier`.

Gallery: `Examples/ControlsGallery`, Slider & Progress screen for the textured
one — it drives a `ProgressBarNode`, and the buttons move both without the quiet
`setValue` echoing back — and the Panels screen for two colour-drawn ones.

## `TiledNode`

```swift
public final class TiledNode: SKNode {
  public enum TilingMode { case automatic, shader, spriteGrid }
  public enum FrameOrientation { case upright, rotatedClockwise }

  public var size: CGSize
  public var tileSize: CGSize
  public private(set) var resolvedMode: TilingMode

  public init(
    texture: SKTexture,
    size: CGSize,
    tileSize: CGSize? = nil,
    tilingMode: TilingMode = .automatic,
    frameOrientation: FrameOrientation = .upright)
}
```

A seamless texture repeated to fill an arbitrary frame. One square art unit
tiles to any aspect ratio, so a background covering several screen sizes and
both orientations needs no per-orientation artwork to draw, ship, or choose
between at runtime.

The content is centred on the node's origin and the **tile phase is anchored at
that origin**, so growing the node adds tiles at its edges instead of shifting
every tile already drawn — a background that re-lays on rotation does not
appear to slide.

Two mechanisms, one contract, picked per texture by `.automatic`:

- **`.shader`** — one sprite and a fragment shader that wraps the sampling
  coordinate. One node, one draw, and a resize is a uniform write rather than a
  relayout, which is why it is the default for full-screen and scrolling
  backgrounds.
- **`.spriteGrid`** — a crop node over `ceil(w/tileW) × ceil(h/tileH)` sprites
  sharing the one texture, with the partial edge tiles clipped. A resize reuses
  the sprites and adds or removes only the difference.

`.automatic` gives a standalone texture the shader and an **atlas frame** the
grid. Pass `.shader` explicitly to override, and read `resolvedMode` for the
outcome.

### Tiling an atlas frame under the shader

Both paths draw an atlas frame. The shader maps the wrapped coordinate back
into the frame's rect on the page before sampling, so it repeats the tile's own
pixels; for a frame the packer turned, pass
`frameOrientation: .rotatedClockwise` and the shader turns it back as it
samples, with `tileSize` still defaulting to the artwork's upright size.

`.automatic` still answers with the grid, because the shader path needs three
things an `SKTexture` does not report:

| Condition | Why |
| --- | --- |
| **The page extrudes** | Nothing clamps a sample to a frame's own rect — a shader reading two texels left of the frame gets the page filler, measured. A wrapped coordinate can land within half a texel of the frame's edge, and the extruded pixel is what it filters against there. `atlaspack` writes 1 px of extrusion and 2 px of padding by default. |
| **`usesMipmaps` off** | Already required on the standalone path: the coordinate discontinuity at a tile boundary breaks derivative-based mip selection. |
| **The frame is untrimmed** | A trimmed frame has no pixels on the page for its transparent margin, and tiling reproduces that margin. `LoadedAtlas.texture(named:)` returns `nil` for a trimmed frame. |

**Magnification is what exposes a missing extrusion, not minification.**
`TiledNodeSpec` measures a 16 pt tile against its own standalone render: packed
without extrusion the worst channel error is 0 at 1:1, 79 of 255 at 1.5×, and
155 of 255 at 4×, because wrapping only lands a sample near the frame's edge
once the tile is drawn larger than its texels. Minified, samples land further
inside the frame. With 1 px of extrusion the fill is bit-identical to the
standalone one at 1:1, at 3.2× minified and at 4× magnified.

Wrapping `v_tex_coord` without the remap — what a hand-written tiling shader
does — produces coordinates spanning the **whole page**, so the fill draws the
page's other sprites and its filler rather than bleeding only at the seams.

### Tiling, seams and filtering

- **The art must be seamless.** Repetition wraps the sampling coordinate, and
  linear filtering interpolates across the wrap point. Opposite edges that
  match render invisibly; edges that do not draw a hard line at every tile
  boundary. Rendering a 2×2 grid and looking at the two interior seams is the
  check — the gallery's tiled screen has a mode that does exactly this.
- **Leave `usesMipmaps` off** (the `SKTexture` default). The coordinate
  discontinuity at a tile boundary breaks derivative-based mip selection, which
  draws a one-texel grid over the whole fill.
- **The two paths agree bit for bit under `.linear`** (the `SKTexture` default)
  at every scale measured: 1:1, 3.2× minified, 4× magnified. Under **`.nearest`
  they agree only at 1:1**, where pixel centres land on texel centres and both
  pick the same texel. Away from it the mean absolute difference is 23 of 255 at
  3.2× minified and 2.5 at 4× magnified — the shader wraps one coordinate across
  a single quad while the grid rasterizes a sprite per tile, so a pixel near a
  texel boundary can round to either side. Pixel art drawn at its own size tiles
  identically whichever mode resolves; pixel art *scaled* under `.nearest` does
  not, so pick a path and keep it. This predates atlas-frame support and is
  independent of it: a standalone texture, an upright frame and a rotated frame
  all measure the same.

`isAccessibilityElement` stays `false`; a tiled background is decoration.

Gallery: `Examples/ControlsGallery`, Tiled backgrounds screen.

## `NineSliceNode`

```swift
public final class NineSliceNode: SKNode {
  public var size: CGSize
  public private(set) var minimumSize: CGSize

  public init(
    texture: SKTexture,
    capInsets: UIEdgeInsets,
    size: CGSize,
    filteringMode: SKTextureFilteringMode? = nil)
}
```

`UIImage.resizableImage(withCapInsets:)` for SpriteKit. The texture is cut into
up to nine slices: the corners keep their natural size, the edges stretch along
one axis, the centre stretches along both. One panel texture therefore serves
every panel size in a game.

The centre may be as small as a single source pixel, which is how to ship a
large soft shadow or a flat-centred panel: the file carries the corner and edge
detail only, and the area between them is one texel stretched.

Insets are in **points of the texture's natural size**, and `top` names the
visual top. Zero on an axis drops the corresponding slices, so
`.init(top: 0, left: 12, bottom: 0, right: 12)` is a three-slice horizontal
stretch and `.zero` degenerates to a plain stretched sprite — 9, 6, 3 and 1
children respectively. `size` is clamped at `minimumSize`, the inset sums, so
the corners never overlap; setting it re-lays the existing slices rather than
rebuilding them, so a layout pass that runs twice leaves the same node tree.

An atlas frame works as the source. **`SKTexture(rect:in:)` does not nest** —
handed a frame, it resolves the rect against the whole page — so this node maps
its slice rects through the frame's `textureRect()` first. Slice rects composed
by hand at a call site sample the packer's filler instead of the frame.

**`SKSpriteNode.centerRect` is the lighter alternative** when its constraints
fit: one node and one draw, but it stretches by *scale* rather than by size,
offers a single filtering mode for the whole texture, and gives no per-slice
access. Use this node when you need layout in points, composition from an atlas
frame, or a node tree a test can inspect.

`isAccessibilityElement` stays `false`.

Gallery: `Examples/ControlsGallery`, Panels screen.

## `ProgressBarNode`

```swift
public final class ProgressBarNode: SKNode, UIAccessibilityIdentification {
  public private(set) var progress: CGFloat
  public var animationDuration: TimeInterval
  public var accessibilityIdentifier: String?

  public init(
    trackTexture: SKTexture, trackCapInsets: UIEdgeInsets,
    fillTexture: SKTexture, fillCapInsets: UIEdgeInsets,
    size: CGSize, fillInset: CGFloat = 0)

  public func setProgress(_ value: CGFloat, animated: Bool = false)
}
```

A determinate horizontal bar. The track and the fill are each a
`NineSliceNode`, so both are authored once at any convenient size and stretch to
whatever the layout asks for — the rounded caps stay round at every width. The
fill is drawn at full length and revealed by a crop mask, which is what keeps
those caps intact: scaling the fill sprite to the progress instead squashes its
left cap as the bar empties. `fillInset` insets the fill inside the track on
both axes.

`progress` is clamped to `0...1` and reports the new value as soon as it is set,
whether or not the change was animated; the animation affects only what is
drawn.

`isAccessibilityElement` is `true`, unlike the decorative nodes in this module:
the percentage this element reads out is how a VoiceOver user learns how far
along a load is. It carries no trait, since the bar does not respond to touch.
Set `accessibilityLabel` and `accessibilityIdentifier` as with the other
controls.

Gallery: `Examples/ControlsGallery`, Progress screen.

## `TextureFilledLabelNode`

```swift
public final class TextureFilledLabelNode: SKNode {
  public var text: String
  public static let fillPadding: CGFloat

  public init(text: String, font: UIFont, fillTexture: SKTexture)
}
```

Text painted with a texture — wood, metal, foil — for the display type a game
puts on a title card. An `SKCropNode` whose mask is the text and whose child is
the fill, which is the entire implementation.

Not a shader: a fragment shader over the glyphs needs the fill's texture
coordinates as a uniform, recalculated on every text change. The crop node
produces the same result from SpriteKit's stencil pass and holds no uniform.

The mask is a `ThemedLabel`, so a `UIFont` the caller resolved renders as
itself, including the system font. `calculateAccumulatedFrame()` reports the
fill's rect: the text's bounds grown by `fillPadding` on each side, since the
fill is drawn slightly proud of the glyphs so the mask does not clip its own
edge pixels. An empty string draws nothing and reports a few points square,
which is what `SKLabelNode` reports for a label with no glyphs.

`isAccessibilityElement` stays `false`, as for decorative art. A caller using
one as a heading sets it to `true` and gets the text read out, because
`accessibilityLabel` defaults to it, also for a node that has a `name`.

Gallery: `Examples/ControlsGallery`, Labels screen.

## `CheckboxNode`

```swift
public final class CheckboxNode: SKSpriteNode, UIAccessibilityIdentification {
  public enum CheckState { case unchecked, checked, mixed }

  public var touchBounds: CGRect?
  public private(set) var state: CheckState
  public var statePublisher: AnyPublisher<CheckState, Never>
  public var isEnabled: Bool
  public var accessibilityIdentifier: String?

  public init(
    uncheckedTexture: SKTexture, checkedTexture: SKTexture,
    mixedTexture: SKTexture? = nil, size: CGSize)

  public func setState(_ state: CheckState, notify: Bool = false)
}
```

Touch handling is `Button`'s — one-finger tracking, `touchBounds` widening for
small artwork, release inside the hit area to commit, re-entry after dragging
out — but the control carries a value rather than firing an action.

The third state is opt-in: passing a `mixedTexture` enables it. A tap cycles
`unchecked ⇄ checked` and maps `mixed` to `checked`, so `setState(.mixed)` is
the only way into `mixed`, called by the code that summarises the underlying
collection. A two-state control asked for `mixed` keeps the unchecked artwork
and still reports `mixed` as its value; the checked picture would contradict
that value.

`setState(_:notify:)` is quiet by default, so a panel can seed the box from
stored state without the change echoing back into the store. `statePublisher`
replays the current state on subscribe, so one sink both seeds and updates a
label.

There is no press highlight: the texture swaps on release, so the drawn state
changes only when the tap commits. Disabling dims the control to 40% alpha and
takes it out of the accessibility tree with a `.layoutChanged` post on the edge,
exactly as `Button` does.

The accessibility value strings are `"unchecked"`, `"checked"` and `"mixed"`,
in English, since this module has no bundle to localize against. In another
language, assign `accessibilityValue` from the sink of `statePublisher`; an
assigned value is read in place of the box's own.

Gallery: `Examples/ControlsGallery`, Checkbox screen.

## `ModalOverlayNode`

```swift
public final class ModalOverlayNode: SKNode {
  public typealias AccessibilityPosting =
    @MainActor (UIAccessibility.Notification) -> Void

  public var onDismissed: (() -> Void)?
  public var animationDuration: TimeInterval
  public var coverSize: CGSize

  public init(
    coverSize: CGSize, panel: SKNode, panelSize: CGSize,
    dimColor: UIColor = UIColor(white: 0, alpha: 0.5),
    dismissesOnBackgroundTap: Bool = false,
    postAccessibilityNotification: @escaping AccessibilityPosting = …)

  public func present(in parent: SKNode, animated: Bool = true)
  public func dismiss(animated: Bool = true)
}
```

The chrome around a modal panel: an input barrier, a dimmer, and the slide-in
that carries the panel onto the screen.

The barrier is one sprite covering the scene with `isUserInteractionEnabled`
set. SpriteKit delivers a touch to the frontmost interactive node containing the
point, so that sprite receives every touch inside the cover and the caller does
not disable and re-enable the nodes behind it. The same sprite is the dimmer,
drawn in `dimColor`.

`present` posts `.layoutChanged` and `dismiss` posts it again once the overlay
has left the tree; `onDismissed` runs after the removal, so a caller that
rebuilds its scene from that callback is not doing it while the overlay is still
a child. Without those posts VoiceOver keeps offering the elements it collected
before the panel appeared, and its focus lands on a button behind the panel. The
poster is injected so a test can pin edge-only posting without observing the real
notification.

Set `coverSize` and the node's `position` from the scene's layout pass: the
cover is centred on the node's origin, so `overlay.position = CGPoint(x:
scene.frame.midX, y: scene.frame.midY)` covers a scene at either anchor point.
A cover sized once at init no longer matches the scene after a rotation, and the
uncovered strip passes touches to the nodes behind it.

The node sets `accessibilityViewIsModal`. An
[`AccessibleSKView`](ModaalSpriteKitUtils.md#accessibleskview) then lists the
panel's elements and nothing behind them. A plain `SKView` does not honour the
property and goes on listing every node of the scene, so a game hosted in one has
to hide the layer behind the modal itself.

The alert *content* is not shipped. A title with two buttons is a
`NineSliceNode`, a `ThemedLabel` and two `Button`s composed at the call site —
about thirty lines, all of them styling decisions specific to one game. The
gallery's Modal screen is that recipe.

Gallery: `Examples/ControlsGallery`, Modal screen.

## `TextInputNode`

```swift
public final class TextInputNode: SKSpriteNode, UIAccessibilityIdentification {
  public struct Style {
    public var font: UIFont
    public var textColor: UIColor
    public var tintColor: UIColor
    public var placeholderColor: UIColor
    public var textInset: CGFloat
    public var keyboardType: UIKeyboardType
    public var returnKeyType: UIReturnKeyType
  }

  public var text: String
  public var textPublisher: AnyPublisher<String, Never>
  public var editingEndedPublisher: AnyPublisher<String, Never>
  public var accessibilityIdentifier: String?

  public init(size: CGSize, style: Style, placeholder: String = "")

  public func beginEditing()
  public func endEditing()
  public func syncOverlayFrame()
  public func detachOverlay()
}
```

Single-line text entry, as a real `UITextField` positioned over the scene.

A field drawn from sprites has to implement a caret, selection handles, a
keyboard accessory, autocorrect, dictation, the loupe and a VoiceOver element.
This node is instead a rectangle of scene geometry with a `UITextField` held
over it, placed through `screenRect(of:)` so it tracks the node under any scale
mode.

- **The overlay exists whenever the node is in a presented scene.** `text` reads
  and writes the field, so the string has one representation rather than a
  SpriteKit label mirroring the field.
- **The frame is re-derived on demand, not watched.** `syncOverlayFrame()` is a
  plain method; the documented call sites are the scene's `didChangeSize(_:)`
  and any camera or layout move. The node installs no registry and no per-frame
  hook. It skips the update while the scene has no area yet: a scene presented
  from `viewDidLoad` is zero-sized until the first layout pass, and converting
  through it yields a NaN rect that `CALayer` raises on.
- **Call `detachOverlay()` from the scene's `willMove(from view:)`.** The
  overlay is a subview of the `SKView`, not of anything the scene owns, so
  presenting a different scene leaves the field on screen over it, still taking
  touches. SpriteKit does not report that transition to a node.
  `removeFromParent()` also tears the overlay down, but takes the node out of
  the scene with it, so a scene presented a second time comes back without its
  field. `detachOverlay()` keeps the node and its text, and the next
  `syncOverlayFrame()` puts a fresh field up. There is no `deinit` teardown
  either: a `deinit` is nonisolated and cannot touch a main-actor `UIView`
  without a strict-concurrency violation.
- **The node does not move content out of the keyboard's way.** Which nodes
  move, and by how much, depends on the scene's layout. Observe
  `UIResponder.keyboardWillChangeFrameNotification`, read
  `keyboardFrameEndUserInfoKey`, and move the content the caller knows about —
  the gallery's Text input screen carries that recipe.
- **The node draws nothing.** Put a `NineSliceNode` behind it for a field
  background.

VoiceOver and UI automation read the `UITextField`, as they do any UIKit control
in the view hierarchy. The node sets `isAccessibilityElement = false` so one
control does not become two stops, and `accessibilityLabel` and
`accessibilityIdentifier` forward to the field.

Gallery: `Examples/ControlsGallery`, Text input screen.

## `SceneMetrics`

```swift
public struct SceneMetrics: Equatable {
  public let sceneSize: CGSize
  public let anchorPoint: CGPoint
  public let safeArea: CGRect

  public init(scene: SKScene, safeArea: CGRect? = nil)

  public var frame: CGRect { get }
  public func position(at unitPoint: UnitPoint) -> CGPoint
  public func safeAreaPosition(at unitPoint: UnitPoint) -> CGPoint
  public func position(at unitPoint: UnitPoint, in rect: CGRect) -> CGPoint
}
```

Layout against unit points instead of coordinates, with the scene's
`anchorPoint` already folded in, so the same code lands correctly whether the
scene's origin is bottom-left (the SpriteKit default) or centred.
`safeAreaPosition(at:)` is the same lookup inside the safe area — that is where
anything tappable near an edge belongs.

## Fonts

```swift
public protocol FontRegistering {
  func register(fontsAt urls: [URL]) throws
  func registerFonts(in bundle: Bundle, extensions: [String]) throws
}

public struct FontLoader: FontRegistering {}
```

Fonts in an app target are listed under `UIAppFonts` in `Info.plist` and
registered by the system at launch. A font inside an SPM resource bundle has no
such list, so it is never registered: `UIFont(name:size:)` returns `nil` and
`SKLabelNode` falls back to Helvetica without logging. Call
`registerFonts(in:extensions:)` at launch, before the first label is built.

`register(fontsAt:)` throws `FontRegistrationError.registrationFailed(url:underlying:)`
on the first file Core Text rejects; a font that is already registered counts as
success, because re-registration happens whenever a resource bundle is loaded
twice. `registerFonts(in:extensions:)` throws `.noFontsFound(bundle:)` when the
bundle holds no file with a matching extension.

### `ThemedLabel`

```swift
public final class ThemedLabel: SKLabelNode, UIAccessibilityIdentification {
  public var displayText: String
  public var pointSize: CGFloat
  public var displayColor: UIColor
  public var accessibilityIdentifier: String?

  public init(_ text: String = "", font: UIFont, color: UIColor)
}
```

A label that renders the `UIFont` it was given. The obvious spelling —
`SKLabelNode(fontNamed: font.fontName)` — takes a *PostScript* name and falls
back to Times New Roman without saying anything when it cannot resolve one; a
family name like `"SF Pro Text"` is not a PostScript name, and the system
font's real name is private. `ThemedLabel` draws from `attributedText` instead,
which skips name resolution entirely.

The cost of that mechanism: the inherited `text`, `fontSize` and `fontColor`
are **inert** on this class — assigning them silently does nothing, because the
label draws from the attributes. Use `displayText`, `pointSize` and
`displayColor`, which re-render on assignment.

The label is an accessibility element with the `.staticText` trait that reads as
`displayText`; an empty one is left out. Set `accessibilityLabel` to have
something else read, `accessibilityIdentifier` for a label a UI test has to find,
such as a score, and `isAccessibilityElement = false` for text that is only
decoration.

Gallery: `Examples/ControlsGallery` uses it for every piece of text it draws —
each screen's title, the captions, and the readouts its controls publish into.

### Multiline and truncation

No helper ships for this: `SKLabelNode`'s own properties do the work, on
`ThemedLabel` too, whose `attributedText` was measured and does not interfere
with them. Set `numberOfLines`, `lineBreakMode` and `preferredMaxLayoutWidth`;
the settings survive a `displayText` change, so a label configured once stays
configured.

Two measured facts about `numberOfLines`. SpriteKit logs nothing in either case,
so both show up as a layout that is wrong by one line:

- **The limit is off by one from its name.** `numberOfLines = 2` draws *three*
  lines, `3` draws four, and so on. To show k lines, set `numberOfLines` to
  k - 1. A panel sized for the number the caller asked for overflows by exactly
  one line.
- **`numberOfLines = 1` does not wrap at all.** At one line the label ignores
  `preferredMaxLayoutWidth` entirely, for every `lineBreakMode` and in either
  property order, so a one-line clamp renders at the string's full width and
  runs past its panel. Shorten the string before assigning it.

**Exactly two rendered lines is therefore unreachable**: `numberOfLines = 1`
does not wrap, and `numberOfLines = 2` draws three.

A plain `SKLabelNode` counts the same way, so this is SpriteKit's behaviour
rather than `ThemedLabel`'s, and it is documented here rather than worked around
in the class. `ThemedLabelSpec` pins all of it by counting rendered lines from
the pixels, not from `calculateAccumulatedFrame()`, whose reported height is one
line short of what is drawn.

Gallery: `Examples/ControlsGallery`, Labels screen, which shows the wrapped,
limited and unclamped cases side by side.
