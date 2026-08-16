# ControlsGallery

An iOS app showcasing the controls and nodes shipped by
`ModaalSpriteKitSupport` and `ModaalSpriteKitUtils`, one screen per control.
It depends on the framework by relative path, so it always demonstrates the
code next to it — there is no version pin to maintain.

The Home screen lists one button per demo page. Each control added to the
framework lands its page here in the same change, together with the page's
tests and screenshot reference — `GalleryCatalogSpec` fails a page that arrives
without one.

## Screens

| Screen | Demonstrates |
| --- | --- |
| Tiled backgrounds | `TiledNode` covering the screen from one 256 pt square, with a control that swaps the shader path for the sprite grid and one that shrinks the tile to a 2×2 seam inspection |
| Panels | `NineSliceNode` resized live by two `Slider`s, over a soft shadow whose 129 pt texture stretches from a one-pixel centre |
| Progress | `ProgressBarNode` stepped and animated, reading out as a percentage to VoiceOver |
| Checkbox | `CheckboxNode` with `statePublisher` driving a label, an 88 pt target around 56 pt of artwork, and what a two-state control does when asked for `mixed` |
| Modal | `ModalOverlayNode` with the alert recipe on top of it — a `NineSliceNode` panel, a `ThemedLabel` title and three `Button`s, composed by the page rather than shipped |
| Text input | `TextInputNode` over a three-slice field background, plus the keyboard avoidance the node leaves to the caller |
| Labels | `TextureFilledLabelNode` cut from the wood tile, and the wrapped, line-limited and unclamped `ThemedLabel` cases side by side |

The Text input screen's field is a `UITextField` held over the scene, so it
appears in the running app but not in that screen's screenshot reference: the
references are rendered offscreen, with no view hierarchy to add the field to.

## Run

```sh
brew install xcodegen   # once
Scripts/generate.sh     # produces ControlsGallery.xcodeproj (gitignored)
open ControlsGallery.xcodeproj
```

Select the `ControlsGallery` scheme and run on any iOS 16+ simulator or
device.

## Layout

- `App/` — thin shell: `AppDelegate`, `SceneDelegate`, `Info.plist`. It
  installs `GalleryRootViewController` as the window root and contains
  nothing else.
- `Libraries/GalleryMain/` — everything the gallery does: the page catalog,
  the hosting view controller, `HomeScene`, every demo scene, and the test
  suite. Local Swift package, so all of it is testable.
- `Art/Gallery/` — the artist's PNGs, outside every build tree. Nothing reads
  them at build or run time; they are the input to `Scripts/pack-atlases.sh`.
- `Libraries/GalleryMain/Sources/GalleryMain/Atlases/` — the packed atlas that
  ships, `Gallery.1.pvr` and its name map, committed. `Textures/` beside it
  holds the one loose PNG. Both are reached only through `GalleryArt`, and sit
  inside the package target because SwiftPM resources must live under their
  target's own directory and the screenshot tests load them with no app
  running.

## Artwork

The eight sprites the pages draw are packed into one atlas, read once by
`TextureAtlasLoader` on the first texture lookup and addressed through
`GallerySprite` — the enum
`atlaspack` generates from the artwork, so a renamed or deleted PNG is a
compile error rather than a `nil` texture. Rebuild after changing a sprite:

```sh
Scripts/pack-atlases.sh
```

It writes `Atlases/Gallery.1.pvr`, `Atlases/Gallery.1.json` and
`GallerySprite.swift`, then verifies all three against the artwork. Commit what
it changes. The packer is pinned in `Scripts/Packer/Package.swift` and is not a
dependency of `GalleryMain`, so a checkout builds and the tests run without it;
it is needed only to *change* the artwork. Packing needs macOS, which is where
the PNGs are decoded.

`tile-wood.png` is not in the atlas. `TiledNode`'s shader path wraps the
sampling coordinate across the whole texture, so a tile sharing a page with
other sprites would repeat them, and the Tiled backgrounds screen forces that
path in order to compare it against the sprite grid. The tile ships as a loose
PNG under `Sources/GalleryMain/Textures/`, and is the one texture `GalleryArt`
vends from outside the atlas.

## Tests

```sh
Scripts/test.sh
```

generates the project, builds the app, and runs the `GalleryMain` suite:
unit specs plus screenshot comparisons against the PNGs committed under
`Libraries/GalleryMain/Tests/GalleryMainTests/ReferenceScreenshots/`.

Screenshots are rendered offscreen at a fixed pixel size with `SKRenderer`,
so their dimensions do not depend on which simulator runs the suite. The
comparison tolerates a small per-channel delta and a bounded fraction of
differing pixels (text antialiasing drifts across OS releases); a real
geometry or texture change fails with the differing percentage. If the
change is intended, re-record:

```sh
TEST_RUNNER_RECORD_SCREENSHOTS=1 Scripts/test.sh
```

Recording rewrites the reference PNGs in the working tree and fails the run by
design, so a CI job left in record mode stays red. Commit the updated PNGs with
the change that caused them.
