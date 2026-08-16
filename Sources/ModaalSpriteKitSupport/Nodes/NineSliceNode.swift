// Copyright (c) 2026 Modaal.dev
// Licensed under the MIT License. See LICENSE file for details.

import SpriteKit
import UIKit

/// A texture stretched with its corners left alone — SpriteKit's answer to
/// `UIImage.resizableImage(withCapInsets:)`.
///
/// The texture is cut into up to nine slices by the cap insets. The four
/// corners keep their natural size, the four edges stretch along one axis, and
/// the centre stretches along both. One panel texture therefore serves every
/// panel size in a game, at whatever aspect ratio the layout produces.
///
/// The centre may be as small as a single source pixel, which is what makes
/// this the way to ship a large soft shadow or a flat-centred panel: the file
/// carries the corner and edge detail only, and the area between them is one
/// texel stretched.
///
/// Insets are in **points of the texture's natural size**, and `top` names the
/// visual top. Zero on an axis drops the corresponding slices, so
/// `.init(top: 0, left: 12, bottom: 0, right: 12)` is a three-slice horizontal
/// stretch and `.zero` degenerates to a plain stretched sprite.
///
/// The content is centred on the node's origin, matching `SKSpriteNode`'s
/// default anchor point.
///
/// **`SKSpriteNode.centerRect` is the lighter alternative** when its
/// constraints fit: it is one node and one draw, but it stretches by *scale*
/// rather than by size, offers a single filtering mode for the whole texture,
/// and gives no per-slice access. This node earns its extra draws through
/// deterministic layout in points, composition from an atlas frame, and a node
/// tree a test can inspect.
///
/// Not an accessibility element: a panel background is decoration, and the
/// controls drawn on top of it are what VoiceOver should reach.
public final class NineSliceNode: SKNode {

  /// The rendered size, in points.
  ///
  /// Setting it re-lays the existing slices rather than rebuilding them, so a
  /// layout pass that runs twice — which is what every rotation does — leaves
  /// the same node tree. Values below `minimumSize` are clamped, so the corner
  /// slices never overlap.
  public var size: CGSize {
    get { contentSize }
    set {
      let clamped = CGSize(
        width: max(newValue.width, minimumSize.width),
        height: max(newValue.height, minimumSize.height))
      guard clamped != contentSize else { return }
      contentSize = clamped
      layoutSlices()
    }
  }

  /// The smallest size that renders without the corners overlapping: the
  /// horizontal and vertical cap-inset sums.
  ///
  /// A texture whose insets consume its whole width or height has no
  /// stretchable band on that axis, and no size larger than the minimum can be
  /// filled — the slices stay at their natural size and leave a gap. That is a
  /// property of the artwork, not something this node can paper over.
  public private(set) var minimumSize: CGSize

  public init(
    texture: SKTexture,
    capInsets: UIEdgeInsets,
    size: CGSize,
    filteringMode: SKTextureFilteringMode? = nil) {
      self.texture = texture
      self.capInsets = capInsets
      self.filteringMode = filteringMode
      self.minimumSize = CGSize(
        width: capInsets.left + capInsets.right,
        height: capInsets.top + capInsets.bottom)
      self.contentSize = CGSize(
        width: max(size.width, capInsets.left + capInsets.right),
        height: max(size.height, capInsets.top + capInsets.bottom))

      super.init()

      buildSlices()
      layoutSlices()
    }

  @available(*, unavailable)
  public required init?(coder aDecoder: NSCoder) {
    fatalError("init(coder:) has not been implemented")
  }

  // MARK: - Private

  /// One band of the texture along an axis: where it starts and how far it
  /// runs, plus its slot in the three-band template so the destination band at
  /// the same slot can be found after the empty ones are dropped.
  private struct Band {
    let slot: Int
    let offset: CGFloat
    let extent: CGFloat
  }

  private let texture: SKTexture
  private let capInsets: UIEdgeInsets
  private let filteringMode: SKTextureFilteringMode?
  private var contentSize: CGSize

  private var sourceColumns = [Band]()
  private var sourceRows = [Band]()
  private var sprites = [[SKSpriteNode]]()

  private func buildSlices() {
    let natural = texture.size()
    guard natural.width > 0, natural.height > 0 else { return }

    sourceColumns = [
      Band(slot: 0, offset: 0, extent: capInsets.left),
      Band(
        slot: 1,
        offset: capInsets.left,
        extent: natural.width - capInsets.left - capInsets.right),
      Band(slot: 2, offset: natural.width - capInsets.right, extent: capInsets.right),
    ].filter { $0.extent > 0 }

    // Rows are listed visual top-down, and their offsets are measured from the
    // texture's *bottom* edge — `UIEdgeInsets.top` names the visual top, while
    // an `SKTexture` unit rect has a bottom-left origin. Those descending
    // offsets are the y-flip. Getting it backwards swaps the top and bottom
    // caps, which is invisible on a symmetric panel and wrong on every other
    // one.
    sourceRows = [
      Band(slot: 0, offset: natural.height - capInsets.top, extent: capInsets.top),
      Band(
        slot: 1,
        offset: capInsets.bottom,
        extent: natural.height - capInsets.top - capInsets.bottom),
      Band(slot: 2, offset: 0, extent: capInsets.bottom),
    ].filter { $0.extent > 0 }

    // `SKTexture(rect:in:)` does **not** nest: given a texture that is itself
    // a frame inside a packed page, it resolves the rect against the page, not
    // against the frame. (Verified: a frame at unit rect (0.25, 0.25, 0.3125,
    // 0.3125) asked for its own lower-left quarter answers `textureRect()` of
    // (0, 0, 0.5, 0.5) — the page's quarter — and a `size()` of the page's
    // quarter too.) So the slice rects are mapped into the frame here; leaving
    // them in the frame's own coordinates slices the neighbouring artwork and
    // the packer's filler instead.
    let frame = texture.textureRect()

    for row in sourceRows {
      var rowSprites = [SKSpriteNode]()
      for column in sourceColumns {
        let unitRect = CGRect(
          x: frame.minX + column.offset / natural.width * frame.width,
          y: frame.minY + row.offset / natural.height * frame.height,
          width: column.extent / natural.width * frame.width,
          height: row.extent / natural.height * frame.height)
        let slice = SKTexture(rect: unitRect, in: texture)
        if let filteringMode {
          slice.filteringMode = filteringMode
        }
        let sprite = SKSpriteNode(texture: slice)
        addChild(sprite)
        rowSprites.append(sprite)
      }
      sprites.append(rowSprites)
    }
  }

  private func layoutSlices() {
    let rect = CGRect(
      x: -contentSize.width / 2,
      y: -contentSize.height / 2,
      width: contentSize.width,
      height: contentSize.height)
    let columns = destinationColumns(in: rect)
    let rows = destinationRows(in: rect)

    for (rowIndex, rowSprites) in sprites.enumerated() {
      let row = rows[rowIndex]
      for (columnIndex, sprite) in rowSprites.enumerated() {
        let column = columns[columnIndex]
        sprite.size = CGSize(width: column.extent, height: row.extent)
        sprite.position = CGPoint(
          x: column.offset + column.extent / 2,
          y: row.offset + row.extent / 2)
      }
    }
  }

  /// The destination bands for the source columns that survived, in the same
  /// order — matched by template slot, so dropping an empty source band drops
  /// its destination band with it.
  private func destinationColumns(in rect: CGRect) -> [Band] {
    let template = [
      Band(slot: 0, offset: rect.minX, extent: capInsets.left),
      Band(
        slot: 1,
        offset: rect.minX + capInsets.left,
        extent: rect.width - capInsets.left - capInsets.right),
      Band(slot: 2, offset: rect.maxX - capInsets.right, extent: capInsets.right),
    ]
    return sourceColumns.map { template[$0.slot] }
  }

  private func destinationRows(in rect: CGRect) -> [Band] {
    let template = [
      Band(slot: 0, offset: rect.maxY - capInsets.top, extent: capInsets.top),
      Band(
        slot: 1,
        offset: rect.minY + capInsets.bottom,
        extent: rect.height - capInsets.top - capInsets.bottom),
      Band(slot: 2, offset: rect.minY, extent: capInsets.bottom),
    ]
    return sourceRows.map { template[$0.slot] }
  }
}
