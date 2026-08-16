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

**`bundle` is the reason this exists.** `SKTextureAtlas(named:)` resolves against
`Bundle.main` and has no bundle-taking overload, so an atlas compiled into a
Swift package's resource bundle is never found: it comes back empty and every
sprite draws as a red X. `AtlasDescriptor` takes the bundle, so artwork can live
in `.module` beside the code that uses it.

The format is a TexturePacker export: `<Name>.<page>.pvr` pages next to
`<Name>.<page>.json` name maps, numbered from 1. Pages must be **uncompressed
RGBA8888 PVR v3, premultiplied, sRGB** — anything else throws rather than
drawing wrong.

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
sprite — never a wrong image. Both accessors read the same table, so the choice
is per sprite, not per atlas. There are `RawRepresentable` overloads of all three
accessors, so a `String`-backed enum of sprite names works directly.

### Errors name the file and the fix

`TextureAtlasError` is thrown, never fatal — resource loading is a gate the app
has to get through, and a game with missing sprites is a bug while a game that
never leaves its splash screen is dead. Each case names the file, sprite or
setting at fault: `atlasNotFound`, `unreadable`, `malformedMap`,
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
assert that a vended sprite renders **byte-identical** to its source PNG, and an
assertion like that is worth something only if the fixture's geometry is
something a reader can check — a committed binary blob would agree with whatever
the loader happens to do. The script's docstring lists which property of the
fixture each test depends on.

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

- **`playerCount` is a budget.** One `AVAudioPlayer` can only be playing once, so
  a tap sound fired faster than it finishes needs several. Every player is
  decoded and held in memory.
- **A play with no free player is dropped, not stolen.** Cutting a sound off
  mid-playback is more noticeable than a missing repeat.
- **Effects that fail to load are skipped.** Playing them is a no-op rather than
  a crash.
- **`AmbientAudioSession` uses the ambient category** — mixes with other apps'
  audio and honours the ringer switch. A game that must be heard over the silent
  switch wants `.playback` instead, which is a product decision, so it is a
  different `AudioSessionActivating` rather than a flag.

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
is a small glyph that needs a finger-sized target.

The button registers itself with VoiceOver and UI automation: it is an
accessibility element with the `.button` trait, its `accessibilityFrame` is the
touch area converted to screen coordinates on every read, and disabling it
removes it from the accessibility tree (and posts `.layoutChanged`, because the
element list is cached). Supply the two things only the caller knows:
`accessibilityLabel` — the localized name VoiceOver reads — and
`accessibilityIdentifier` — the stable automation handle that survives copy
edits and localization.

## `Slider`

```swift
public final class Slider: SKSpriteNode, UIAccessibilityIdentification {
  public enum State { case normal, dragging, disabled }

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
  public func setValue(_ newValue: CGFloat, notify: Bool = false)
  public func setContentSize(_ newSize: CGSize, trackHeight: CGFloat, thumbDiameter: CGFloat)
}
```

`Button`'s sibling: a continuous `0...1` control that draws its own track, fill
and thumb from the colours it is given. The parts a hand-rolled slider gets
wrong are already handled — the drag is tracked by touch identity, tapping
anywhere on the strip jumps the thumb there and begins the drag, the value
emits **during** the drag rather than on release, the node's whole `size` is
the touch target rather than the 4pt track, and a cancelled touch does not
leave the thumb stuck.

`setValue` defaults to `notify: false`, so a settings panel can seed the thumb
from stored state without the change echoing back into the service that stored
it. `valuePublisher` replays the current value on subscribe.

VoiceOver treats it as `.adjustable`: one swipe moves 10% of the range, the
value reads as a percentage, and the reported frame is the whole touch strip.
As with `Button`, set `accessibilityLabel` and `accessibilityIdentifier`.

## `TiledNode`

```swift
public final class TiledNode: SKNode {
  public enum TilingMode { case automatic, shader, spriteGrid }

  public var size: CGSize
  public var tileSize: CGSize
  public private(set) var resolvedMode: TilingMode

  public init(
    texture: SKTexture,
    size: CGSize,
    tileSize: CGSize? = nil,
    tilingMode: TilingMode = .automatic)
}
```

A seamless texture repeated to fill an arbitrary frame. This is the answer to
background art that has to cover several screen sizes and both orientations:
one square art unit tiles to any aspect ratio, so there is no per-orientation
artwork to draw, ship, or choose between at runtime.

The content is centred on the node's origin and the **tile phase is anchored at
that origin**, so growing the node adds tiles at its edges instead of shifting
every tile already drawn — a background that re-lays on rotation does not
appear to slide.

Two mechanisms, one contract, picked per texture by `.automatic`:

- **`.shader`** — one sprite and a fragment shader that wraps the sampling
  coordinate. One node, one draw, and a resize is a uniform write rather than a
  relayout, which is what makes it the right default for full-screen and
  scrolling backgrounds.
- **`.spriteGrid`** — a crop node over `ceil(w/tileW) × ceil(h/tileH)` sprites
  sharing the one texture, with the partial edge tiles clipped. A resize reuses
  the sprites and adds or removes only the difference.

`.automatic` gives a standalone texture the shader and an **atlas frame** the
grid. Under the shader a frame's texture coordinates span its sub-rect of the
page, so wrapping them samples whatever was packed alongside; remapping through
`textureRect()` is possible, but linear filtering still bleeds the neighbour at
the sub-rect edge unless the packer guarantees per-frame padding. Pass
`.shader` explicitly to override, and read `resolvedMode` for the outcome.

### Tiling, seams and filtering

- **The art must be seamless.** Repetition wraps the sampling coordinate, and
  linear filtering interpolates across the wrap point. Opposite edges that
  match render invisibly; edges that do not draw a hard line at every tile
  boundary. Rendering a 2×2 grid and looking at the two interior seams is the
  check — the gallery's tiled screen has a mode that does exactly this.
- **Leave `usesMipmaps` off** (the `SKTexture` default). The coordinate
  discontinuity at a tile boundary breaks derivative-based mip selection, which
  draws a one-texel grid over the whole fill.
- **`.nearest` filtering behaves identically on both paths**, so pixel art
  tiles the same way whichever mode resolves.

Not an accessibility element: a background is decoration.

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
its slice rects through the frame's `textureRect()` first. Composing them by
hand at a call site instead is the mistake that slices the packer's filler.

**`SKSpriteNode.centerRect` is the lighter alternative** when its constraints
fit: one node and one draw, but it stretches by *scale* rather than by size,
offers a single filtering mode for the whole texture, and gives no per-slice
access. This node earns its extra draws through deterministic layout in points,
composition from an atlas frame, and a node tree a test can inspect.

Not an accessibility element.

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

`progress` is clamped to `0...1` and reports the new value immediately whether
or not the change was animated — the animation is how the bar catches up, not
what the bar currently means.

An accessibility element, unlike the decorative nodes beside it: a progress
readout is interface, and a player using VoiceOver has no other way to learn how
far along a load is. It carries no trait — nothing here responds to touch — and
reads its value as a percentage. Set `accessibilityLabel` and
`accessibilityIdentifier` as with the other controls.

Gallery: `Examples/ControlsGallery`, Progress screen.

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

Fonts in an app target are listed in `Info.plist` and registered by the system.
Fonts inside an SPM resource bundle are not — nothing registers them, so
`UIFont(name:size:)` returns `nil` and `SKLabelNode` silently falls back to
Helvetica. Registering explicitly, early, is the fix.

`register(fontsAt:)` throws `FontRegistrationError.registrationFailed(url:underlying:)`
on the first file Core Text rejects; a font that is already registered counts as
success, because re-registration happens whenever a resource bundle is loaded
twice. `registerFonts(in:extensions:)` throws `.noFontsFound(bundle:)` when the
bundle holds no file with a matching extension.

### `ThemedLabel`

```swift
public final class ThemedLabel: SKLabelNode {
  public var displayText: String
  public var pointSize: CGFloat
  public var displayColor: UIColor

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
