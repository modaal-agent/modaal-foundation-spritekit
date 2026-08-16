// Copyright (c) 2026 Modaal.dev
// Licensed under the MIT License. See LICENSE file for details.

import ModaalSpriteKitSupport
import SpriteKit

/// `TiledNode` covering the whole screen from one 256 pt square.
///
/// The page is the argument for tiling: rotate the device and the same art
/// covers the new aspect ratio with no second file and no runtime choice
/// between a portrait and a landscape asset. Two controls make the rest
/// checkable — one swaps the drawing path, and the two paths must be
/// indistinguishable; the other shrinks the tile so more seams are on screen at
/// once, which is how the artwork's seamlessness is inspected.
///
/// The tile is an **atlas frame**, not a standalone texture, so the forced
/// `.shader` path here is `TiledNode` tiling a sub-rect of the packed page.
/// That works because `atlaspack` extrudes the frame by a pixel; the seam
/// inspection below magnifies the tile, which is the case a page packed
/// without extrusion would fail.
final class TiledBackgroundScene: DemoScene {

  /// The tile's authored size. Drawing it at exactly this keeps the artwork at
  /// 1:1, which is where a seam is easiest to see.
  private static let nativeTileSize = CGSize(width: 256, height: 256)

  private var tiled: TiledNode
  private let pathButton: Button
  private let seamButton: Button
  private let caption: ThemedLabel

  private var forcedPath: TiledNode.TilingMode = .shader
  private var isInspectingSeams = false

  init(size: CGSize) {
    tiled = TiledNode(
      texture: GalleryArt.texture(GalleryArt.tileWood),
      size: size,
      tileSize: Self.nativeTileSize,
      tilingMode: .shader)
    tiled.name = "tiled.fill"
    tiled.zPosition = -10

    pathButton = makeGalleryButton(
      title: "Path: shader", name: "tiled.path", identifier: "gallery.tiled.path")
    seamButton = makeGalleryButton(
      title: "Seams: 2×2", name: "tiled.seams", identifier: "gallery.tiled.seams")

    caption = ThemedLabel(
      "", font: .systemFont(ofSize: 14), color: SKColor(white: 1, alpha: 0.85))
    caption.name = "tiled.caption"
    caption.verticalAlignmentMode = .center

    super.init(size: size, title: "Tiled backgrounds", identifier: "tiled")

    pathButton.action = { [weak self] in self?.togglePath() }
    seamButton.action = { [weak self] in self?.toggleSeamInspection() }
  }

  override func buildContent() {
    addChild(tiled)
    addChild(pathButton)
    addChild(seamButton)
    addChild(caption)
    updateCaption()
  }

  override func layoutContent(_ metrics: SceneMetrics) {
    // The fill covers the whole scene, chrome included: a background that
    // stopped at the safe area would leave the notch and the home indicator
    // sitting on bare colour.
    tiled.position = metrics.position(at: .center)
    tiled.size = metrics.frame.size
    tiled.tileSize = currentTileSize(in: metrics)

    let area = contentArea(metrics)
    caption.position = CGPoint(x: area.midX, y: area.minY + 84)
    pathButton.position = CGPoint(x: area.midX - 76, y: area.minY + 40)
    seamButton.position = CGPoint(x: area.midX + 76, y: area.minY + 40)
  }

  // MARK: - Private

  /// In seam-inspection mode the tile is sized so exactly two rows fit the
  /// screen's height — a 2×2 view whose interior seams meet in the middle,
  /// which is where a mismatched edge is unmissable.
  private func currentTileSize(in metrics: SceneMetrics) -> CGSize {
    guard isInspectingSeams else { return Self.nativeTileSize }
    let side = max(1, metrics.frame.height / 2)
    return CGSize(width: side, height: side)
  }

  private func togglePath() {
    forcedPath = forcedPath == .shader ? .spriteGrid : .shader
    // `resolvedMode` is decided when the node is built, so switching paths
    // replaces the node rather than setting a property. A game picks its path
    // once, at load, and never runs this swap.
    let replacement = TiledNode(
      texture: GalleryArt.texture(GalleryArt.tileWood),
      size: tiled.size,
      tileSize: tiled.tileSize,
      tilingMode: forcedPath)
    replacement.name = tiled.name
    replacement.zPosition = tiled.zPosition
    replacement.position = tiled.position

    tiled.removeFromParent()
    tiled = replacement
    addChild(replacement)

    setGalleryButtonTitle(
      forcedPath == .shader ? "Path: shader" : "Path: grid", on: pathButton)
    updateCaption()
  }

  private func toggleSeamInspection() {
    isInspectingSeams.toggle()
    setGalleryButtonTitle(
      isInspectingSeams ? "Seams: off" : "Seams: 2×2", on: seamButton)
    tiled.tileSize = currentTileSize(in: SceneMetrics(scene: self))
    updateCaption()
  }

  private func updateCaption() {
    let path = tiled.resolvedMode == .shader ? "one sprite and a shader" : "a clipped grid"
    let tile = Int(tiled.tileSize.width.rounded())
    caption.displayText = "\(tile) pt tile, drawn as \(path)."
  }
}
