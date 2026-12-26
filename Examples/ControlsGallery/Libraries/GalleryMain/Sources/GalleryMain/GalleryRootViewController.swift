// Copyright (c) 2026 Modaal.dev
// Licensed under the MIT License. See LICENSE file for details.

import ModaalSpriteKitSupport
import ModaalSpriteKitUtils
import SpriteKit
import UIKit

/// The gallery's only view controller: owns the `SKView`, presents
/// `HomeScene`, and swaps demo scenes in and out as pages open and close.
///
/// The view is an `AccessibleSKView`, so VoiceOver and a UI test find the
/// pages' controls, and a scene they have read is freed when its page closes.
///
/// The app target instantiates this and nothing else — everything the gallery
/// does lives in this package, where the test suite can reach it.
public final class GalleryRootViewController: UIViewController {

  private let catalog: [GalleryPage]

  /// Whether to stop the app when a scene that has left the screen is still in
  /// memory a second later. The UI tests launch with `-ChecksLeftScenes YES`.
  private let checksLeftScenes = UserDefaults.standard.bool(forKey: "ChecksLeftScenes")

  public convenience init() {
    self.init(catalog: GalleryCatalog.pages)
  }

  public init(catalog: [GalleryPage]) {
    self.catalog = catalog
    super.init(nibName: nil, bundle: nil)
  }

  @available(*, unavailable)
  public required init?(coder: NSCoder) {
    fatalError("init(coder:) is not supported")
  }

  public override func loadView() {
    view = AccessibleSKView()
  }

  public override func viewDidLoad() {
    super.viewDidLoad()
    showHome()
  }

  private var skView: SKView {
    // `loadView` installs an `SKView` and nothing replaces it.
    view as! SKView
  }

  func showHome() {
    let scene = HomeScene(
      size: skView.bounds.size,
      catalog: catalog) { [weak self] page in
        self?.show(page)
      }
    present(scene)
  }

  func show(_ page: GalleryPage) {
    let scene = page.makeScene(skView.bounds.size)
    scene.scaleMode = .resizeFill
    // Every catalogued page is a `DemoScene` — `GalleryCatalogSpec` asserts
    // it — so this is where a page gets its way back rather than each page
    // having to be handed one.
    (scene as? DemoScene)?.onBack = { [weak self] in self?.showHome() }
    present(scene)
  }

  private func present(_ scene: SKScene) {
    if checksLeftScenes, let leaving = skView.scene {
      DispatchQueue.main.asyncAfter(deadline: .now() + 1) { [weak leaving] in
        assert(leaving == nil, "\(leaving!) is still in memory a second after it left the screen")
      }
    }
    skView.presentScene(scene)
  }
}
