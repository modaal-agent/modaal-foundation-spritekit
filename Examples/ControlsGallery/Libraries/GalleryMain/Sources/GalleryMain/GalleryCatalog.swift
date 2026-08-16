// Copyright (c) 2026 Modaal.dev
// Licensed under the MIT License. See LICENSE file for details.

/// The ordered list of demo pages Home shows.
///
/// Each control added to `ModaalSpriteKitSupport` lands its page here in the
/// same change that adds the control, together with the page's tests and its
/// committed screenshot reference. The catalog therefore matches the set of
/// shipped controls at every commit.
///
/// Main-actor isolated: a page's scene factory is main-actor work, which makes
/// the page values themselves non-`Sendable`.
@MainActor
public enum GalleryCatalog {
  public static let pages: [GalleryPage] = [
    GalleryPage(id: "tiled", title: "Tiled backgrounds") { size in
      TiledBackgroundScene(size: size)
    },
    GalleryPage(id: "panels", title: "Panels") { size in
      PanelsScene(size: size)
    },
    GalleryPage(id: "progress", title: "Progress") { size in
      ProgressScene(size: size)
    },
    GalleryPage(id: "checkbox", title: "Checkbox") { size in
      CheckboxScene(size: size)
    },
    GalleryPage(id: "modal", title: "Modal") { size in
      ModalScene(size: size)
    },
    GalleryPage(id: "textinput", title: "Text input") { size in
      TextInputScene(size: size)
    },
    GalleryPage(id: "labels", title: "Labels") { size in
      LabelsScene(size: size)
    },
  ]
}
