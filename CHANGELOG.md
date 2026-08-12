# Changelog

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
