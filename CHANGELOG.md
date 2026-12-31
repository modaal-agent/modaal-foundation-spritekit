# Changelog

## [0.1.6] — 2026-12-31

Additive and source-compatible: every 0.1.5 call site compiles unchanged. An atlas
can ship compressed pages, which make the installed app smaller.

### Upgrading

Pages that an app has already load as before. To ship compressed ones, update this
package first and pack the atlases again afterwards: 0.1.5 and older refuse such a
page with `unsupportedPage`.

### Added

- **Pages packed with LZFSE** (`ModaalSpriteKitSupport`),
  `<Name>.<page>.pvr.lzfse` beside the name map. The sprites are drawn with the
  same pixels as from a plain page. For 60 scenes of flat drawings the page files
  shrink from 3,485 to 69 MiB, for 720 sprites of painted art from 285 to 77.
- **Pages of ASTC 4×4 blocks** (`ModaalSpriteKitSupport`), plain or packed with
  LZFSE. Packed, the same page files take 39 and 34 MiB. The sprites are drawn
  close to the artwork instead of with its exact pixels. The blocks are turned
  into pixels while the atlas loads, because `SKTexture(data:size:)` takes nothing
  else, so a loaded page costs the memory of a plain one.

## [0.1.5] — 2026-12-27

Source-compatible: every 0.1.4 call site compiles unchanged. A control takes the
touches inside its `touchBounds`, and VoiceOver reads what a node says now.

### Upgrading

Where a control has `touchBounds` larger than its artwork:

- **Look at what lies behind the area.** A touch there is the control's now. It
  went to the node behind it before.
- **Look at a layout that measures the control with
  `calculateAccumulatedFrame()`.** The frame includes the area.

### Fixed

- **`touchBounds` of `Button`, `Slider` and `CheckboxNode` takes touches beside the
  artwork** (`ModaalSpriteKitSupport`). SpriteKit sent a control only the touches on
  its own frame, so a larger area changed the control's accessibility frame and
  nothing else.
- **VoiceOver reads a label that has changed** (`ModaalSpriteKitUtils`), and so do UI
  tests. For a node whose class overrides `accessibilityLabel`, an
  `AccessibleSKView` gave the text that was assigned to the node before. The same
  held for the value and the hint.
- **`CheckboxNode` and `Slider` keep an assigned `accessibilityValue`**
  (`ModaalSpriteKitSupport`), so an app in another language says its own word for
  "checked". Assign it on each change; `nil` brings the control's own back.

## [0.1.4] — 2026-12-26

Additive and source-compatible. VoiceOver and UI tests find the controls of a
SpriteKit scene, and a scene they have read is freed when it leaves the screen.

### Upgrading

An app that presents its scenes through `SceneNavigator` gets this with the
update. One with a view controller of its own creates an `AccessibleSKView` where
it created an `SKView`. In either:

- **Remove a line that made the whole view one accessibility element** to keep its
  scenes from being held. With it the controls stay hidden.
- **Hand iOS a node's stand-in instead of the node.** `node.accessibilityStandIn`
  is the argument of a notification and the target of a custom rotor's result, it
  is what `UIAccessibility.focusedElement(using:)` returns, and
  `accessibilityElementIsFocused()` is a question for it.
- **Make a node an accessibility element if a UI test found it by its `name`.** A
  plain `SKView` lists every node, and SpriteKit reads the name of one that has no
  label. Only elements are listed now; give the node an identifier to find it by.

### Added

- **`AccessibleSKView`** (`ModaalSpriteKitUtils`) — an `SKView` that lists its
  scene's accessibility elements in reading order, through stand-ins that hold
  their node weakly. It leaves out what is hidden and what lies inside a control,
  keeps to the `accessibilityElements` a node or the scene was given, lists only
  the panel while a modal node is up, includes the view's own subviews such as a
  text field, and from iOS 18 finds the element drawn on top under a finger.
- **`SKNode.accessibilityStandIn`** (`ModaalSpriteKitUtils`) — the element to pass
  with a notification that moves VoiceOver to a control.
- **`ThemedLabel` reads as its text** (`ModaalSpriteKitSupport`) — an element
  with the `.staticText` trait and an `accessibilityIdentifier`. `SKLabelNode`
  reads `text`, which this class leaves empty, so its labels had no name.
- **`SceneNavigator` posts `.screenChanged`** (`ModaalSpriteKitRIBs`) — when a
  presentation has replaced a scene, right before its completion, so VoiceOver
  moves on to the new one.
- **`Examples/ControlsGallery`, UI tests** — three tests in which iOS reads the
  running app's elements. The two about scenes and panels fail with a plain
  `SKView`.

### Fixed

- **A scene that VoiceOver or a UI test had read stayed in memory** after the next
  one was presented, on iOS 26 and 27. iOS keeps a strong reference to each object
  a view hands it until the elements are read again, and a plain `SKView` hands it
  the scene. In a Debug build of an app on CombineRIBs the leak detector then
  stopped the app a second after the scene's RIB had detached.
- **`ModalOverlayNode` hides what is behind its panel from VoiceOver** in an
  `AccessibleSKView`. A plain `SKView` does not honour
  `accessibilityViewIsModal`, which the 0.1.2 documentation left open.
- **A disabled `Button`, `Slider` or `CheckboxNode` takes its title with it.** The
  control left the accessibility tree and the label inside it stayed.
- **A `TextureFilledLabelNode` with a `name` reads as its text.** In an app it read
  as the name.

## [0.1.3] — 2026-08-16

Additive and source-compatible: every 0.1.2 call site compiles unchanged.
`Slider` learned to draw itself from artwork, and the example app grew a screen,
a sound layer and an art pass.

### Added

- **`Slider`, texture-backed drawing** — a second initialiser taking a track
  texture with cap insets, an optional `Slider.Fill` and a thumb texture, beside
  the one taking three colours. Only the drawing differs: the touch handling,
  the value, the publisher and the accessibility are the same code either way.
  The track and the fill are each a `NineSliceNode`, so a strip authored once
  stretches to any width with its ends intact, and the fill is revealed by a
  crop mask rather than scaled — which is what stops its left cap being squashed
  as the slider empties. Both backings now fill up to the thumb's centre, so the
  filled part meets the thumb instead of trailing it by half a thumb at the top
  of the range.

  `Slider.Fill` is optional because slider artwork usually ships as a track and
  a thumb with no filled state to draw, and its `inset` applies to the track's
  height as well as its length, so the fill re-derives its own size when a
  layout pass changes `trackHeight`.

  `setContentSize(_:trackHeight:thumbSize:)` joins the `thumbDiameter` overload:
  the travel is inset by the thumb's width so it never hangs off either end, and
  artwork is often not square. The existing overload is now the square case
  spelled shorter.
- **`Examples/ControlsGallery`, Buttons screen** — one button per thing
  `Button` does that a `touchesEnded`-only implementation does not: a pressed
  texture with a press scale, `touchBounds` widened past the artwork and
  outlined so the difference is visible, and a disabled texture on a button
  that leaves the accessibility tree while disabled.
- **`Examples/ControlsGallery`, sound** — three effects behind `GallerySound`
  and one preloaded `SoundEffectsPlayer`. The pages play them and the controls
  do not: a press on the Buttons screen, the panel slide and the committing
  button on the Modal screen, and a tenth crossed on the Slider & Progress
  screen. Which press deserves a sound is a decision about the screen, so it
  is made at the call site.

### Changed

- **`Examples/ControlsGallery`, Home** — the landing screen draws a `TiledNode`
  background from the same 256 pt wood square the Tiled backgrounds page uses,
  under a scrim that keeps the list readable over the grain. The tile is
  re-sized by the layout pass rather than rebuilt, so a rotation adds tiles at
  the edges instead of sliding the fill.
- **`Examples/ControlsGallery`, Progress → Slider & Progress** — the page gained
  a `Slider` driving the bar, so the input control and the read-only one report
  the same number side by side. The buttons move the thumb through the quiet
  `setValue(_:notify:)`, which is what stops the change echoing back and setting
  the bar twice. The page id stays `progress`, so its screenshot reference and
  its accessibility identifiers did not move. Its slider is built from the atlas
  — a rope with a ring at either end, held by 48 pt cap insets and stretched
  between them — while the two on the Panels screen stay colour-drawn, so both
  initialisers are exercised by a screen that runs.
- **`Examples/ControlsGallery`, artwork** — the packed atlas grew from nine
  sprites to fourteen with the button set and the slider pair, and is now
  1068×328. `GalleryArtSpec` compares each frame's size per axis with a small
  tolerance rather than as an equal `CGSize`: `SKTexture.size()` multiplies a
  frame's unit rect back out by the page dimensions, so adding a sprite changes
  the page width and moves which frames divide it exactly.

### Fixed

- **README test counts** — the package suite is 380, not the 364 the README
  carried: the seven specs added with `TiledNode`'s atlas-frame support landed
  after that figure was written and before 0.1.2 was tagged, and nine more come
  with the textured `Slider`. The example app's count moves 54 → 71 with this
  wave's specs.

## [0.1.2] — 2026-08-16

Additive, source-compatible. Seven new nodes — three that display and four that
interact — and `Examples/ControlsGallery`, the app that demonstrates them a
screen at a time. `TiledNode` also learned to tile an atlas frame, and the
gallery's own artwork moved into a packed atlas, so the loader is exercised by
something that runs rather than by unit tests alone.

### Added

- **`Examples/ControlsGallery`** — an iOS app with one screen per shipped
  control, built against the working tree by path so a page can demo a control
  before it is tagged. Its suite pins each screen's rendering with screenshot
  comparisons against committed reference PNGs, rendered offscreen through
  `SKRenderer` at a fixed pixel size so they do not depend on which simulator
  runs them. CI generates, builds and tests it on every push.

- **`CheckboxNode`** (`ModaalSpriteKitSupport`) — `Button`'s touch handling
  carrying a value instead of firing an action. The third state is opt-in with a
  `mixedTexture`; a tap maps `mixed` to `checked`, so `setState(.mixed)` is the
  only way in and the code summarising a partly-selected collection is what
  calls it. `setState` is quiet by default, so seeding from stored state does
  not echo back into the store, and `statePublisher` replays on subscribe.
- **`ModalOverlayNode`** (`ModaalSpriteKitSupport`) — input barrier, dimmer and
  panel slide, with `.layoutChanged` posted on both edges so VoiceOver
  re-collects its elements instead of landing on a button behind the panel. The
  barrier is one sprite with `isUserInteractionEnabled` set, so the caller does
  not have to disable and re-enable the nodes behind the modal. The alert
  *content* is not shipped: it is a thirty-line recipe on the gallery's Modal
  screen, composed from `NineSliceNode`, `ThemedLabel` and `Button`.
- **`TextInputNode`** (`ModaalSpriteKitSupport`) — single-line entry as a real
  `UITextField` held over the scene through `screenRect(of:)`, so the keyboard,
  selection, autocorrect and VoiceOver come from UIKit rather than from sprites.
  The field holds the text; the node installs no position registry, and it does
  not move content out of the keyboard's way, which the docs show the caller
  doing. Call `detachOverlay()` from the scene's `willMove(from:)`: presenting a
  different scene does not remove the outgoing scene's nodes, and the field is a
  subview of the view rather than of the scene.
- **`TextureFilledLabelNode`** (`ModaalSpriteKitSupport`) — text painted with a
  texture, as an `SKCropNode` masked by a `ThemedLabel`. Not a shader: a
  fragment shader over the glyphs needs the fill's texture coordinates as a
  uniform, recalculated on every text change, where the stencil pass holds no
  uniform.

- **`TiledNode`** (`ModaalSpriteKitSupport`) — a seamless texture repeated to
  fill an arbitrary frame: one square unit covers every aspect ratio, so a
  background needs no per-orientation artwork. Two mechanisms behind one
  contract — a fragment shader that wraps the sampling coordinate (one node,
  one draw, resize is a uniform write) and a clipped sprite grid — with
  `.automatic` giving a standalone texture the shader and an atlas frame the
  grid, because a frame's texture coordinates span its sub-rect of the page and
  wrapping them samples the neighbouring artwork. The tile phase is anchored at
  the node's origin, so a background that re-lays on rotation grows at its
  edges instead of sliding.
- **`NineSliceNode`** (`ModaalSpriteKitSupport`) —
  `UIImage.resizableImage(withCapInsets:)` for SpriteKit: corners fixed, edges
  stretched along one axis, centre along both, from cap insets in points of the
  texture's natural size. A centre as small as one source pixel lets a large
  soft shadow ship as a small file. Zero insets drop their slices, so the
  same type is the three-slice strip and, at `.zero`, a plain stretched sprite.
  `size` is clamped at the inset sums and re-lays the existing slices rather
  than rebuilding them.
- **`ProgressBarNode`** (`ModaalSpriteKitSupport`) — a determinate bar built
  from two `NineSliceNode`s, the fill revealed by a crop mask so its caps stay
  round at every value rather than squashing as the bar empties. Clamped
  `0...1`, optionally animated, and an accessibility element that reads its
  value as a percentage, which is how a VoiceOver user learns how far along a
  load is.

- **`TiledNode` tiles an atlas frame under the shader** — previously the shader
  path was standalone-textures-only in practice, and `.shader` on a frame drew
  the whole page rather than the tile. The fragment shader now maps the wrapped
  coordinate back into the frame's rect before sampling, and
  `frameOrientation: .rotatedClockwise` handles a frame the packer turned, on
  both paths, with `tileSize` still defaulting to the artwork's upright size.
  `.automatic` is unchanged and still answers with the grid: the shader path
  needs an extruded page, `usesMipmaps` off and an untrimmed frame, and an
  `SKTexture` reports none of the three. The standalone shader source is kept
  separate rather than folded into the general one, so renders that existed
  before this change are bit-identical after it.

  Two measurements behind that, both in `TiledNodeSpec`. Nothing clamps a
  sample to a frame's own rect — a shader reading outside one gets the page
  filler — and **magnification, not minification, is what exposes a page packed
  without extrusion**: against the same tile drawn standalone, the worst channel
  error is 0 at 1:1, 79 of 255 at 1.5× and 155 of 255 at 4×, because wrapping
  lands a sample within half a texel of the frame's edge only once the tile is
  drawn larger than its texels. With `atlaspack`'s default 1 px extrusion the
  fill is bit-identical to the standalone one at every scale measured.

### Documented

- **Multiline and truncation** (`docs/ModaalSpriteKitSupport.md`, Fonts). No
  wrapping helper ships: `SKLabelNode`'s `numberOfLines`, `lineBreakMode` and
  `preferredMaxLayoutWidth` do the work, and `ThemedLabel`'s `attributedText`
  does not interfere with them. Two measured facts are documented instead.
  `numberOfLines` is off by one from its name — `2` draws three lines — so a
  panel sized for the number asked for overflows by one. And `numberOfLines = 1`
  ignores `preferredMaxLayoutWidth` entirely, for every line break mode, so a
  one-line clamp renders at full width. Exactly two rendered lines is therefore
  unreachable. Both hold for a plain `SKLabelNode` too, and `ThemedLabelSpec`
  pins them by counting rendered lines from the pixels.
- **The atlas path, end to end** (`Examples/ControlsGallery`). The gallery's
  artwork moved from nine loose PNGs into one packed page read by
  `TextureAtlasLoader`, so the loader, `AtlasDescriptor`'s `bundle` field and
  the generated-enum lookup are exercised by a running app rather than by unit
  tests alone. The source PNGs live outside every build tree in
  `Examples/ControlsGallery/Art/Gallery`; `Scripts/pack-atlases.sh` packs them
  with `atlaspack` and writes the page, the map and `GallerySprite.swift`, all
  three committed so a checkout needs no packer. Every screenshot reference
  still matches, which is the check that the premultiplied page renders what
  the PNGs did.

## [0.1.1] — 2026-08-12

Additive, source-compatible. Everything here came out of the first external
build sessions on these modules: each addition is something a real game had to
write by hand, harvested and generalized.

### Added

- **`Slider`** (`ModaalSpriteKitSupport`) — a continuous `0...1` control that
  draws its own track, fill and thumb, built the way `Button` is. The drag is
  tracked by touch identity, tapping anywhere on the strip jumps the thumb
  there, the value emits *during* the drag rather than on release, the whole
  node `size` is the touch target, and a cancelled touch releases the thumb.
  `setValue(_:notify:)` defaults to quiet so a settings panel can seed the
  thumb without echoing into the service that stored the value.
- **Accessibility on the controls.** `Button` and `Slider` now register with
  VoiceOver and UI automation out of the box: accessibility elements with the
  `.button` / `.adjustable` traits, `accessibilityFrame` computed from the
  touch area in screen coordinates on every read, removal from the
  accessibility tree while disabled (with the `.layoutChanged` notification the
  cached element list requires), and an `accessibilityIdentifier` property via
  `UIAccessibilityIdentification`, which `SKNode` does not otherwise adopt.
  VoiceOver reads `Slider` as a percentage and moves it 10% per swipe.
- **`SKNode.screenRect(of:)`** (`ModaalSpriteKitUtils`) — the node-to-screen
  conversion an `accessibilityFrame` needs: node → scene → view (y flip, scale
  mode) → screen, via `convertPoint(toView:)` rather than arithmetic that is
  only correct for `.resizeFill` at a centred anchor. Returns `nil` off screen.
- **`ThemedLabel`** (`ModaalSpriteKitSupport`) — the `SKLabelNode` subclass
  that renders the `UIFont` it was given by drawing from `attributedText`,
  instead of the `fontNamed:` PostScript lookup that falls back to Times New
  Roman without saying anything. Owns `displayText`, `pointSize` and
  `displayColor`; the inherited `text`, `fontSize` and `fontColor` are inert on
  it, and the class comment says so.
- **Back and bounce easing** (`ModaalSpriteKitUtils`) — the family grows from
  nineteen curves to twenty-five: `easeInBack` / `easeOutBack` /
  `easeInOutBack` (overshoot, like elastic — `easeOutBack` is the classic
  pop-in) and `easeInBounce` / `easeOutBounce` / `easeInOutBounce` (bounded,
  rebounding). Same naming idiom, same endpoint guarantees, same test coverage
  per family.
- **`CGPoint.distance(to:)` and `distanceSquared(to:)`**
  (`ModaalSpriteKitUtils`) — alongside the existing `length` pair; the squared
  form answers "within radius r?" without the square root.

### Changed

- `ModaalSpriteKitUtils` now imports UIKit (for `screenRect(of:)`), so all
  three modules do. It still has no package dependencies.
- The timing-curve statics are typed `SpriteKitTimingFunctions.Curve`, a new
  `@Sendable (Float) -> Float` typealias, instead of the non-`Sendable`
  `SKActionTimingFunction`. Source-compatible — `Curve` converts implicitly
  wherever an `SKActionTimingFunction` is expected — and it removes the
  concurrency warning each of the stored curves carried.

## [0.1.0] — 2026-08-12

First public release. Three products, previously three separate in-tree packages
inside a set of iOS app templates.

**This is a `0.x` line.** Minor releases may break API while the package
stabilises. Pin with `.upToNextMinor(from:)` rather than `from:` — SwiftPM's
`from: "0.1.0"` means `0.1.0 ..< 1.0.0`, which would accept a breaking `0.2.0`
without asking.

### Added

- **`ModaalSpriteKitUtils`** — arithmetic operators on `CGSize`, `CGPoint`,
  `CGVector`, `CGRect` and `UnitPoint`, plus `clamp` and `lerp`; breadth-first
  `SKNode` search by name; the shared offscreen `Renderer` with
  `SKTexture.cropped(to:cornerRadius:)`, `SKTexture.draw(size:scale:draw:)` and
  `roundToHairline`; nineteen easing curves in `SpriteKitTimingFunctions`,
  applied with `SKAction.withTimingMode` / `withTimingFunction`.
- **`ModaalSpriteKitSupport`** — `TextureAtlasLoader` and the
  `AtlasDescriptor` / `LoadedAtlas` / `AtlasSpriteNode` types for
  TexturePacker-format atlases read from any bundle; `TextureAtlasPreloader`;
  `BackgroundMusicPlayer` and `SoundEffectsPlayer` behind `MusicPlaying` /
  `SoundEffectsPlaying`, with `AmbientAudioSession` and the `SoundEffect`
  protocol; the `Button` node; `SceneMetrics`; `FontLoader`.
- **`ModaalSpriteKitRIBs`** — `BaseScene` with its lifecycle and safe-area
  publishers; `SceneNavigator` behind `SceneNavigable`; `SceneRouting`,
  `NodeRouting`, `SceneControllable`, `NodeControllable`; and the `Router`
  extension with `attachNode`, `detachNode` and `firstChild(ofType:)`.
- CI: `xcodebuild test` on an iOS Simulator destination, running all three
  suites.

### Changed from the in-tree packages

These matter to anyone moving from a copy of the originals.

- **Every module took a `Modaal` prefix.** `SpriteKitUtils` →
  `ModaalSpriteKitUtils`, `SpriteKitSupport` → `ModaalSpriteKitSupport`,
  `SpriteKitRIBs` → `ModaalSpriteKitRIBs`. Swift module names are one flat
  namespace, and the likeliest collision is a consuming game's own module. A
  rename rewrites every consumer's `import` lines, so it happened before the
  first public tag rather than after.
- **Three packages became one package with three products.** The `path:`
  dependencies between them (`SpriteKitSupport` → `SpriteKitUtils`,
  `SpriteKitRIBs` → `SpriteKitUtils`) are now intra-package `.target()`
  dependencies. A consumer still names one product and links only its closure.
- **`CombineExtensions` is now `ModaalCombine`, resolved from
  [modaal-foundation-core](https://github.com/modaal-agent/modaal-foundation-core).**
  It was a sibling `path:` dependency in-tree. `ModaalSpriteKitSupport` is the
  only module that uses it. Core is pinned `.upToNextMinor(from: "0.1.0")`,
  which means core tags before this package, always.
- **`Scripts/make-atlas-fixture.py` moved to the repository root's `Scripts/`.**
  In-tree it lived inside the `SpriteKitSupport` package directory, so a Python
  fixture generator shipped inside a Swift package. Its output path argument is
  now `Tests/ModaalSpriteKitSupportTests/Fixtures`.
- **`Package.resolved` is no longer checked in.** A library does not pin its
  dependency graph; the consuming project's `Package.resolved` is the one that
  decides.
- **Complete concurrency checking is on for every target**, as warnings under
  the Swift 5 language mode. 97 at this release. CI does not gate on them yet.
  The atlas value types and `TextureAtlasLoader` were already `Sendable` in the
  originals and stay that way.
- **`Button`'s internal scale-action key is now
  `"ModaalSpriteKitSupport.Button.scale"`**, following the module rename. It is
  private, but it is observable through `SKNode.action(forKey:)`, so a consumer
  that reached for the old string will not find it.
- Test files moved from `Sources/<Module>Tests/` to `Tests/<Module>Tests/`, and
  test bundles follow their targets: `ModaalSpriteKitUtilsTests`, and so on. The
  two test-support files named after their module are now `TestSupport.swift`.
- **The `.iOS(.v16)` floor is unchanged** — all three originals declared it.
