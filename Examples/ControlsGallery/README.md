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
- `Libraries/GalleryMain/Sources/GalleryMain/Art/` — the demo artwork, reached
  only through `GalleryArt`. It sits inside the package target rather than
  beside the app because SwiftPM resources must live under their target's own
  directory, and the screenshot tests load it with no app running. Moving the
  set into a packed atlas read by `TextureAtlasLoader` is a change to
  `GalleryArt` alone.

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

Recording rewrites the reference PNGs in the working tree and fails the run
— a CI job left in record mode cannot go green. Commit the updated PNGs with
the change that caused them.
