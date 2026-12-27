# ControlsGallery

An iOS app showcasing the controls and nodes shipped by
`ModaalSpriteKitSupport` and `ModaalSpriteKitUtils`, one screen per control.
It depends on the framework by relative path, so it always demonstrates the
code next to it — there is no version pin to maintain.

The Home screen lists one button per demo page, over a `TiledNode` background:
one 256 pt square covers both orientations, so Home ships no second image and
makes no runtime choice between a portrait and a landscape one. Each control
added to the framework lands its page here in the same change, together with
the page's tests and screenshot reference — `GalleryCatalogSpec` fails a page
that arrives without one.

## Screens

| Screen | Demonstrates |
| --- | --- |
| Buttons | `Button`'s three states, a `touchBounds` wider than the artwork and outlined so the difference shows, and a disabled button that leaves the accessibility tree. Each press plays `tap.m4a` from the button's own `action` |
| Tiled backgrounds | `TiledNode` covering the screen from one 256 pt square, with a control that swaps the shader path for the sprite grid and one that shrinks the tile to a 2×2 seam inspection |
| Panels | `NineSliceNode` resized live by two colour-drawn `Slider`s, over a soft shadow whose 129 pt texture stretches from a one-pixel centre |
| Slider & Progress | A texture-backed `Slider` driving a `ProgressBarNode`: the `.adjustable` control a finger moves and the read-only bar that reports the same number, plus buttons that step and animate the bar and move the thumb without echoing back. The track is a rope with a ring at each end, stretched between them by cap insets |
| Checkbox | `CheckboxNode` with `statePublisher` driving a label, an 88 pt target around 56 pt of artwork, and what a two-state control does when asked for `mixed` |
| Modal | `ModalOverlayNode` with the alert recipe on top of it — a `NineSliceNode` panel, a `ThemedLabel` title and three `Button`s, composed by the page rather than shipped. The slide plays `whoosh.m4a` both ways; only the committing button adds `confirm.m4a` |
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
- `UITests/` — the UI tests of the running app.
- `Art/Gallery/` — the artist's PNGs, outside every build tree. Nothing reads
  them at build or run time; they are the input to `Scripts/pack-atlases.sh`.
- `Libraries/GalleryMain/Sources/GalleryMain/Sounds/` — the three `.m4a` files,
  copied into the bundle as authored. Unlike the artwork there is no packing
  step, so these live inside the target rather than beside the app.
- `Libraries/GalleryMain/Sources/GalleryMain/Atlases/` — the packed atlas that
  ships, `Gallery.1.pvr` and its name map, committed. Reached only through
  `GalleryArt`, and inside the package target because SwiftPM resources must
  live under their target's own directory and the screenshot tests load the
  atlas with no app running.

## Artwork

All fourteen sprites the pages draw are packed into one atlas, read once by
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

`tile-wood.png` is in the atlas along with the rest, which is what the Tiled
backgrounds screen demonstrates: it forces `TiledNode`'s shader path, and that
path reads a frame correctly given a page that extrudes. Do not repack with
`--extrude 0` — the extruded pixel is what a wrapped coordinate filters against
at the frame's edge, and without it a magnified tile picks up its neighbours.
`GalleryArtSpec` asserts the tile's rect sits strictly inside the page.

## Sound

Three effects, about 16 KB together, in
`Libraries/GalleryMain/Sources/GalleryMain/Sounds/`. They are authored files
copied into the bundle — there is no packing step for audio — and
`GallerySound` names them, with one `SoundEffectsPlayer` preloaded on first
use so no file is decoded inside a touch handler.

The pages play them; the controls do not. No control in
`ModaalSpriteKitSupport` takes a sound service, because which press deserves a
sound is a decision about the screen. A missing or unreadable file yields no
player and `play(_:)` returns silently, so `GalleryArtSpec` checks each file
resolves rather than leaving a dropped sound to go unnoticed.

## Tests

```sh
Scripts/test.sh
```

generates the project, builds the app and runs its UI tests, then runs the
`GalleryMain` suite: unit specs plus screenshot comparisons against the PNGs
committed under
`Libraries/GalleryMain/Tests/GalleryMainTests/ReferenceScreenshots/`.

The UI tests cover what needs iOS to read the elements or to deliver a touch: a
scene that was read is freed once it has left the screen, an open panel hides the
controls behind it, a heading is found by its identifier and reads as its text, and
a touch beside a control's artwork reaches the control. They launch the app
with `-ChecksLeftScenes YES`, which stops it when a scene is still in memory a
second after it left, so a scene that is held is reported as a crash of the app.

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
