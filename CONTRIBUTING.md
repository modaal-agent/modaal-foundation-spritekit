# Contributing

This guide is for contributors to the package itself. If you are consuming it,
start from the [README](README.md).

## 1. This repository is public, and nothing in it names a private consumer

No internal product or repository names, no internal file paths, no
private-specification decision IDs or section numbers, and no instructions for
wiring these modules into one particular downstream project. That covers prose,
code comments, test names, commit messages and any generated artifact.

Write for someone who found this repository on its own: "a consuming project",
not which one. Measurements and findings are welcome — describe them without
naming where they were measured.

The deliberate exceptions are `Modaal.dev` as the copyright holder, which is
what a licence is for, and the `Modaal` module prefix, which is the public API.

**Release notes are not generated from commit messages.** They are the
[CHANGELOG.md](CHANGELOG.md) entry, written by a person. A release page is as
public as a README, and a generated one publishes whatever a commit message
happened to contain.

## 2. Every product stays independently consumable

A consumer names one product and SwiftPM builds its closure and nothing else.
That property is the reason this is one package with three products rather than
one module, and it is easy to lose by accident:

- **`ModaalSpriteKitUtils` has no package dependencies and does not get any.** A
  project that wants coordinate arithmetic and timing curves should not resolve
  a RIBs framework to get them.
- **`ModaalSpriteKitRIBs` does not depend on `ModaalSpriteKitSupport`.** The RIB
  hosting layer and the atlas/audio layer are usable separately, and a game that
  wants the atlas loader without RIBs should not link CombineRIBs.
- Adding a dependency to any product is a change to what every consumer of it
  resolves. Say in the PR what it buys.

## 3. The module names are the public API

`ModaalSpriteKitUtils`, `ModaalSpriteKitSupport`, `ModaalSpriteKitRIBs`.
Renaming one breaks every consumer's `import` lines and manifest, so it needs
the version bump described under [Releases](#7-releases) and a CHANGELOG entry
giving the old and new names.

The prefix is there to keep the names unique. Swift module names are a single
flat namespace, and two modules of the same name anywhere in one build graph is
a hard build error, including when the second one is a module the consuming app
wrote itself.

## 4. Platform floor is a published contract

`.iOS(.v16)`, package-wide. Raising it strands consumers on the old floor, so it
is a breaking release (see [Releases](#7-releases)) with a CHANGELOG entry that
says which product needed it and why.

There is no watchOS floor and no watchOS lane: every module imports SpriteKit
and UIKit.

## 5. Concurrency: the warning count only goes down

Every target compiles with complete concurrency checking
(`.enableExperimentalFeature("StrictConcurrency")`) under the Swift 5 language
mode. CI does not fail on those warnings today — there are 97 at `0.1.0` — but
new code is expected to add none, and the number in the README is kept current.
When it reaches zero, CI starts gating on it.

These warnings reach consumers as errors. A consumer building in the Swift 6
language mode sees this package's annotations rather than its warnings: an
unannotated type is non-`Sendable` to them, and every isolation crossing is an
error in their build.
`Sendable` conformances and `@MainActor` annotations on the public surface are
therefore API, and adding one can be a breaking change for a consumer that
conforms to the protocol.

The atlas types are the ones where this is already load-bearing: `AtlasFrame`,
`AtlasNameMap`, `AtlasDescriptor`, `LoadedAtlas` and `TextureAtlasLoader` are
`Sendable` because loading is meant to run off the main thread and the result
handed to scenes afterwards. Do not weaken those.

## 6. Tests

The suites use Quick and Nimble and need a simulator host, so the gate is
`xcodebuild test` rather than `swift test`. Run
[`Scripts/test.sh`](Scripts/test.sh) — it picks an available simulator, and CI
runs the same file, so a green run locally and a green run in CI mean the same
thing:

```sh
Scripts/test.sh

# or against a specific device
TEST_DESTINATION='platform=iOS Simulator,name=iPhone 17 Pro' Scripts/test.sh
```

What has cost time before:

- **The atlas fixture is generated.** `Tests/ModaalSpriteKitSupportTests/Fixtures`
  is checked in, but it is written by
  [`Scripts/make-atlas-fixture.py`](Scripts/make-atlas-fixture.py). Regenerate
  it there rather than editing the bytes; the script's docstring lists which
  property of the fixture each test depends on, and several tests compare
  rendered output to the source PNGs byte for byte.
- **The fixtures are declared `.copy("Fixtures")`, not `.process`.** The loader
  looks pages up by name in a subdirectory and `.process` flattens the tree; it
  would also re-encode the fixture PNGs the tests compare against. The gallery's
  `Atlases` resource is `.copy` for the same first reason.
- **The gallery's atlas is generated too.** Its page, its name map and
  `GallerySprite.swift` are committed, and
  [`Examples/ControlsGallery/Scripts/pack-atlases.sh`](Examples/ControlsGallery/Scripts/pack-atlases.sh)
  writes all three from the PNGs in `Examples/ControlsGallery/Art/Gallery`. Edit
  a PNG, run the script, commit what it changes. Editing the page or the enum
  directly leaves them disagreeing with the artwork, which `atlaspack verify`
  reports on the next run.
- **A test that needs a `@testable import` of a second module needs that module
  declared** on the test target. The import also resolves through another
  target's dependency, but that path breaks the moment the intermediate target
  drops the dependency, and the error names the import rather than the manifest.
- **The suites run without the accessibility runtime.** iOS loads it into an app
  when something reads the elements, and never into the package's test host. In a
  spec, SpriteKit and UIKit report empty accessibility frames, an `SKLabelNode` is
  no element, a node without a label has none even if it has a `name`, a node
  keeps an assigned `accessibilityElementsHidden`, and
  `accessibilityIdentifierBlock` gives no identifier. In an app none of this
  holds. Test what depends on a reader in the gallery's
  [UI tests](Examples/ControlsGallery/UITests).

One standing rule for new tests:

- **Test doubles never live in a product's `Sources/`, `#if DEBUG`
  included.** A DEBUG gate keeps a double out of release binaries, not out of
  the module's API surface or its compile graph. A double one test target
  uses lives in that test target; a double shared across targets or with
  consumers ships in a dedicated test-support library product that only test
  targets link.

## 7. Releases

- Bare semver tags — `0.1.0`, not `v0.1.0`.
- Cutting a release means: write the [CHANGELOG.md](CHANGELOG.md) entry, commit,
  then tag that commit.

**This is a `0.x` line, and a breaking change goes in a minor bump.** The
package is still settling; `0.1.0` → `0.2.0` may rename or remove API, with the
CHANGELOG entry saying what moved. Patch releases (`0.1.1`) stay
source-compatible. Once the shape stops moving, `1.0.0` is cut and the usual
major-for-breaking rule takes over.

**Say so in the README when a breaking minor lands.** SwiftPM does not treat
`0.x` the way some other package managers do: `from: "0.1.0"` resolves to
`0.1.0 ..< 1.0.0`, so a consumer who used `from:` picks up a breaking `0.2.0` on
their next resolve without being asked. The README tells consumers to write
`.upToNextMinor(from:)` instead; keep that instruction accurate, because
SwiftPM applies no other guard on a `0.x` minor.

**This package pins
[modaal-foundation-core](https://github.com/modaal-agent/modaal-foundation-core),
so core tags first, always.** While core is on a `0.x` line the pin is
`.upToNextMinor(from:)`, so *every* core minor — not only the breaking ones —
needs a pin bump and a release here. The alternative pin, `from:`, would let a
breaking core `0.2.0` into this build with no edit in this repository at all.
Both pins become `from:` when core reaches `1.0.0`.

## 8. Licensing of contributions

MIT, inbound = outbound: submitting a PR means you agree your contribution is
licensed under the [MIT License](LICENSE). There is no CLA.

Third-party code carries its attribution in the file that uses it and an entry
in [NOTICE](NOTICE). Adding code from elsewhere means adding both, in the same
commit.

## 9. Code style

- Two-space indent; the existing files are the reference.
- Every file starts with `// Copyright (c) 2026 Modaal.dev` and the MIT line.
- Public declarations carry a doc comment saying what the caller gets, not what
  the implementation does.
- Protocols name the capability (`MusicPlaying`, `TextureAtlasLoading`,
  `SceneNavigable`), so a feature depends on the capability rather than on
  `AVAudioPlayer` or `SKView`. New collaborators follow that shape and are
  injected through an initializer with a working default, so a suite never has
  to reach the real thing.
- **Ordering around the node tree is part of the contract, not an
  implementation detail.** `attachNode` attaches before the node enters the
  tree; `detachNode` removes the node before detaching; `BaseScene` sends
  `.willMoveFromView` last. Each of those has a comment saying what breaks if it
  is reversed — keep the comment with the code if you move it.
