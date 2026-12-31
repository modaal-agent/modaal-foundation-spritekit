# modaal-foundation-spritekit

Three Swift packages for SpriteKit games on iOS: geometry and timing helpers, a
texture-atlas loader with a game audio layer, and SpriteKit hosting for
[CombineRIBs](https://github.com/modaal-agent/CombineRIBs).

They were written as separate in-tree packages inside a set of iOS app
templates. They are one versioned package here, and each is a product a consumer
names on its own.

The non-SpriteKit tier — `ModaalSupport`, `ModaalCombine`, `ModaalTheming`,
`ModaalDiagnostics`, `ModaalAppServices`, `ModaalRIBsExtensions` — is a separate
package,
[modaal-foundation-core](https://github.com/modaal-agent/modaal-foundation-core),
because SwiftPM resolves one package per repository URL. This package depends on
it.

## Install

```swift
// Package.swift
dependencies: [
  .package(
    url: "https://github.com/modaal-agent/modaal-foundation-spritekit.git",
    .upToNextMinor(from: "0.1.0")),
],
targets: [
  .target(
    name: "MyGame",
    dependencies: [
      .product(name: "ModaalSpriteKitUtils", package: "modaal-foundation-spritekit"),
      .product(name: "ModaalSpriteKitSupport", package: "modaal-foundation-spritekit"),
    ]
  ),
]
```

SwiftPM builds only the targets in the dependency closure of the products you
name, so taking `ModaalSpriteKitUtils` does not compile — or link — CombineRIBs.

**Use `.upToNextMinor(from:)`, not `from:`, while this is a `0.x` line.** Minor
releases may break API until the package stabilises at `1.0.0`, and SwiftPM does
not treat `0.x` specially: `from: "0.1.0"` means `0.1.0 ..< 1.0.0`, so it would
pick up a breaking `0.2.0` on the next resolve. `.upToNextMinor(from: "0.1.0")`
means `0.1.0 ..< 0.2.0`, and moving to `0.2.0` becomes a deliberate edit against
the CHANGELOG.

`modaal-foundation-core` is pinned the same way, and it is a *range*, not an
`exact:`, so a project that also names core directly resolves one copy of it.

## Products

| Product | Depends on | Docs |
| --- | --- | --- |
| `ModaalSpriteKitUtils` | — | [docs/ModaalSpriteKitUtils.md](docs/ModaalSpriteKitUtils.md) |
| `ModaalSpriteKitSupport` | `ModaalSpriteKitUtils`, `ModaalCombine` | [docs/ModaalSpriteKitSupport.md](docs/ModaalSpriteKitSupport.md) |
| `ModaalSpriteKitRIBs` | `ModaalSpriteKitUtils`, CombineRIBs | [docs/ModaalSpriteKitRIBs.md](docs/ModaalSpriteKitRIBs.md) |

**`ModaalSpriteKitUtils`** — arithmetic operators on `CGSize`, `CGPoint`,
`CGVector` and `CGRect` (including `UnitPoint` multiplication, so layout reads as
fractions of a reference size); breadth-first node search by name;
`AccessibleSKView`, the `SKView` that lists a scene's controls for VoiceOver and
UI tests, and that leaves no scene in memory after they have read it; a shared
offscreen renderer for flattening a node subtree into a texture, with
texture cropping and pixel-snapping helpers; `SKNode.screenRect(of:)`, the
node-to-screen conversion an `accessibilityFrame` needs; and twenty-five easing
curves as `SKActionTimingFunction` values, applied through
`SKAction.withTimingFunction`. No package dependencies.

**`ModaalSpriteKitSupport`** — a TexturePacker-format atlas loader that reads
from **any** bundle, which `SKTextureAtlas(named:)` cannot do; it reads pages
packed with LZFSE and pages of ASTC blocks, it vends rotated and trimmed sprites
as nodes of their authored size, and its errors name the file and the fix. Plus
a game audio pair (`MusicPlaying`, `SoundEffectsPlaying`,
with persisted volumes and injectable collaborators), and the control slate:
`Button`, `Slider` and `CheckboxNode` — touch-tracked by identity and registered
with VoiceOver and UI automation out of the box, with `Slider` drawing from
three colours or from artwork for the same touches, value and publisher — `ModalOverlayNode` for the
input barrier, dimmer and slide around a caller-composed panel, and
`TextInputNode`, which holds a real `UITextField` over the scene rather than
rebuilding a caret and a selection loupe out of sprites. On the display side
`TiledNode`, `NineSliceNode`, `ProgressBarNode` and `TextureFilledLabelNode`: a
seamless fill that removes per-orientation background art, cap-inset stretching
that makes one panel texture serve every panel size, a determinate bar whose
caps stay round at every value, and text cut out of a texture. Plus
`SceneMetrics` for laying out against unit points and the safe area, runtime
font registration for fonts shipped in a package, and `ThemedLabel`, the
`SKLabelNode` subclass that renders the `UIFont` it was given instead of falling
back to Times New Roman.

**`ModaalSpriteKitRIBs`** — `BaseScene` with a lifecycle publisher and
safe-area-aware layout; `SceneNavigator`, the `UIViewController` that owns the
`SKView` and tells VoiceOver when the scene changed, behind the `SceneNavigable`
protocol routers actually depend on;
`SceneRouting` / `NodeRouting` for the two RIB shapes; and the `Router`
operations for attaching a child RIB as a scene or as a node in the right order.

## Example app

[`Examples/ControlsGallery`](Examples/ControlsGallery) is an iOS app with one
demo screen per shipped control, built against the working tree by path. Its
test suite pins each screen's rendering with screenshot comparisons against
committed reference PNGs, and its UI tests read the running app's elements; CI
generates, builds and tests it on every push. See
[its README](Examples/ControlsGallery/README.md) for running and re-recording.

Its artwork is a worked example of the atlas path: the source PNGs sit outside
every build tree in `Examples/ControlsGallery/Art/Gallery`, and
[`Scripts/pack-atlases.sh`](Examples/ControlsGallery/Scripts/pack-atlases.sh)
packs them with [`atlaspack`](https://github.com/modaal-agent/atlaspack) into
the committed page and name map that `TextureAtlasLoader` reads. Its sound is
the matching example for the audio layer: three effects behind one preloaded
`SoundEffectsPlayer`, played by the pages rather than by the controls.

## Platforms

`.iOS(.v16)`, declared package-wide. Every module imports SpriteKit and UIKit,
so there is no watchOS lane here — unlike `modaal-foundation-core`, which
advertises two watch-consumable products.

## Concurrency

`swift-tools-version:5.9`, with complete concurrency checking enabled as
warnings on every target (`.enableExperimentalFeature("StrictConcurrency")`).
Language mode does not propagate through `import` — a Swift 6 consumer can use
this package regardless — but annotations do, which is why the checking is on
from the first commit rather than added later.

The checking currently reports **117 warnings** — 43 in `Sources/`, 74 in
`Tests/` — across all three modules: SpriteKit's main-actor isolation reached
from synchronous nonisolated code, non-`Sendable` captures, and static
properties of non-`Sendable` type. It was 88 at `0.1.1`. Every warning added
since is in a *spec*, where a `QuickSpec` closure builds a node or a view — the
same pattern `ButtonSpec` and `SliderSpec` carry. `TextInputNodeSpec` accounts
for most of them, because its harness stands up a `UIWindow`, an `SKView` and a
presented scene. `Sources/` has added none. Fixing the specs belongs to a
Swift 6 pass over the whole test suite.

The atlas types (`AtlasFrame`, `AtlasNameMap`, `LoadedAtlas`,
`TextureAtlasLoader`) are already `Sendable`, because loading is meant to happen
off the main thread. CI does not fail on these warnings; when the count reaches
zero it will.

## Tests

`xcodebuild test` against an iOS Simulator destination — the suites use Quick
and Nimble, which need a simulator host. [`Scripts/test.sh`](Scripts/test.sh)
picks an available simulator and runs them; CI runs the same file.

```sh
Scripts/test.sh

# or against a specific device
TEST_DESTINATION='platform=iOS Simulator,name=iPhone 17 Pro' Scripts/test.sh
```

446 tests across three suites, plus 71 in the example app's own package and four
UI tests of the running app
([`Examples/ControlsGallery/Scripts/test.sh`](Examples/ControlsGallery/Scripts/test.sh),
which CI runs as a second job). The texture-atlas fixture they read is generated
by [`Scripts/make-atlas-fixture.py`](Scripts/make-atlas-fixture.py), not
hand-authored — see [docs/ModaalSpriteKitSupport.md](docs/ModaalSpriteKitSupport.md).

Quick and Nimble are test-target dependencies. SwiftPM does not resolve a
non-root package's test dependencies, so a project that consumes this package
does not fetch them.

## Contributing

See [CONTRIBUTING.md](CONTRIBUTING.md). Release history is in
[CHANGELOG.md](CHANGELOG.md).

## License

MIT — see [LICENSE](LICENSE). Third-party attributions are in [NOTICE](NOTICE).
