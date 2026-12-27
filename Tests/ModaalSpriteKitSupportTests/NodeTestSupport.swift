// Copyright (c) 2026 Modaal.dev
// Licensed under the MIT License. See LICENSE file for details.

import CoreGraphics
import Nimble
import SpriteKit
import UIKit

// ============================================================================
// Textures for the display-node tests.
//
// These nodes cut a texture up and put the pieces somewhere else, so the
// assertions that matter are rendered ones: a slice map can agree with itself
// and still be y-flipped, and any arrangement of nine rectangles looks like a
// panel. The fixtures here are therefore built out of flat, uniquely coloured
// cells, so a rendered pixel names the source cell it came from.
//
// Colours are drawn as sRGB and read back through the same offscreen render
// path the atlas tests use, so the round trip is exact and the comparisons
// below need only a small tolerance for edge antialiasing.
// ============================================================================

/// The nine cells of a slice fixture, in reading order: visual top-left first.
///
/// Every colour is distinct, so a rendered sample identifies exactly which
/// source cell reached that part of the node. A y-flip swaps the first and
/// last rows, an x-flip the first and last columns, and either fails as a
/// named pair of mismatched cells.
let sliceFixtureColors: [[UIColor]] = [
  [.rgb(255, 0, 0), .rgb(0, 255, 0), .rgb(0, 0, 255)],
  [.rgb(255, 255, 0), .rgb(255, 0, 255), .rgb(0, 255, 255)],
  [.rgb(255, 255, 255), .rgb(0, 0, 0), .rgb(128, 128, 128)],
]

extension UIColor {
  static func rgb(_ red: Int, _ green: Int, _ blue: Int) -> UIColor {
    UIColor(
      red: CGFloat(red) / 255, green: CGFloat(green) / 255, blue: CGFloat(blue) / 255,
      alpha: 1)
  }
}

/// A texture whose nine cap-inset cells are each a flat, distinct colour.
///
/// `capInsets` describes the same bands the node under test will be given, so
/// a correct render puts cell (row, column) exactly where the destination band
/// of that name is.
func makeSliceFixtureTexture(
  size: CGSize = CGSize(width: 40, height: 40),
  capInsets: UIEdgeInsets,
  colors: [[UIColor]] = sliceFixtureColors) -> SKTexture {
    // Rows are listed top-down here because `UIGraphicsImageRenderer` draws in
    // UIKit coordinates, where y grows downwards — the same order the colour
    // table is written in.
    let columnWidths = [
      capInsets.left, size.width - capInsets.left - capInsets.right, capInsets.right,
    ]
    let rowHeights = [
      capInsets.top, size.height - capInsets.top - capInsets.bottom, capInsets.bottom,
    ]

    let image = makeImage(size: size) { context in
      var y: CGFloat = 0
      for (rowIndex, height) in rowHeights.enumerated() {
        var x: CGFloat = 0
        for (columnIndex, width) in columnWidths.enumerated() {
          context.setFillColor(colors[rowIndex][columnIndex].cgColor)
          context.fill(CGRect(x: x, y: y, width: width, height: height))
          x += width
        }
        y += height
      }
    }
    return SKTexture(image: image)
  }

/// A texture of four differently coloured quadrants.
///
/// Asymmetric on both axes, so a tiling test can tell a repeated pattern from
/// a stretched one and a flipped one.
func makeQuadrantTexture(size: CGSize = CGSize(width: 16, height: 16)) -> SKTexture {
  let image = makeImage(size: size) { context in
    let half = CGSize(width: size.width / 2, height: size.height / 2)
    let cells: [(CGPoint, UIColor)] = [
      (CGPoint(x: 0, y: 0), .rgb(255, 0, 0)),
      (CGPoint(x: half.width, y: 0), .rgb(0, 255, 0)),
      (CGPoint(x: 0, y: half.height), .rgb(0, 0, 255)),
      (CGPoint(x: half.width, y: half.height), .rgb(255, 255, 0)),
    ]
    for (origin, color) in cells {
      context.setFillColor(color.cgColor)
      context.fill(CGRect(origin: origin, size: half))
    }
  }
  return SKTexture(image: image)
}

/// A flat texture, for the cases where only geometry is under test.
func makeFlatTexture(
  size: CGSize = CGSize(width: 16, height: 16), color: UIColor = .rgb(0, 128, 255))
  -> SKTexture {
    let image = makeImage(size: size) { context in
      context.setFillColor(color.cgColor)
      context.fill(CGRect(origin: .zero, size: size))
    }
    return SKTexture(image: image)
  }

/// `texture` seen as a frame packed inside a larger page.
///
/// The node under test receives the sub-texture, so a slice or tile map that
/// assumes it owns the whole image fails here while passing on a standalone
/// texture. That is the difference `TiledNode.automatic` detects and
/// `NineSliceNode` composes through.
///
/// - Parameters:
///   - extrude: Edge pixels repeated outward, as a packer writes them. `0`
///     leaves the filler colour immediately outside the frame, which is what
///     makes a bleeding sampler visible; `1` is `atlaspack`'s default and is
///     what lets a wrapped coordinate filter correctly at the frame edge.
///   - rotatedClockwise: Store the artwork turned 90° clockwise in a
///     transposed rect, the way a packer stores a frame it records as
///     `rotated`.
func makeAtlasFrame(
  of texture: SKTexture,
  pageSize: CGSize = CGSize(width: 128, height: 128),
  extrude: CGFloat = 0,
  rotatedClockwise: Bool = false) -> SKTexture {
    let upright = UIImage(cgImage: texture.cgImage())
    let packedImage = rotatedClockwise ? turnedClockwise(upright) : upright
    let packedSize = packedImage.size

    // Placed away from the page's own edges, so a map that reaches outside the
    // frame samples the page's filler rather than running off the texture and
    // being clamped back into range. Measured from the bottom-left, matching
    // the unit rect below; UIKit draws from the top-left, hence the subtraction.
    let origin = CGPoint(x: 32, y: 32)
    let topLeft = CGPoint(
      x: origin.x, y: pageSize.height - origin.y - packedSize.height)

    let pageImage = makeImage(size: pageSize) { context in
      context.setFillColor(UIColor.rgb(0, 0, 0).cgColor)
      context.fill(CGRect(origin: .zero, size: pageSize))
      UIGraphicsPushContext(context)
      if extrude > 0 {
        drawExtrusion(of: packedImage, at: topLeft, width: extrude)
      }
      packedImage.draw(at: topLeft)
      UIGraphicsPopContext()
    }

    let unitRect = CGRect(
      x: origin.x / pageSize.width,
      y: origin.y / pageSize.height,
      width: packedSize.width / pageSize.width,
      height: packedSize.height / pageSize.height)
    return SKTexture(rect: unitRect, in: SKTexture(image: pageImage))
  }

/// `image` turned 90° clockwise, in a transposed box.
private func turnedClockwise(_ image: UIImage) -> UIImage {
  let size = image.size
  return makeImage(size: CGSize(width: size.height, height: size.width)) { context in
    UIGraphicsPushContext(context)
    // The renderer's space has y growing downwards, so a positive rotation is
    // clockwise on screen. Turning about the box's centre puts the transposed
    // image back inside it.
    context.translateBy(x: size.height / 2, y: size.width / 2)
    context.rotate(by: .pi / 2)
    image.draw(at: CGPoint(x: -size.width / 2, y: -size.height / 2))
    UIGraphicsPopContext()
  }
}

/// The frame's own edge pixels, repeated `width` points outward on all sides.
///
/// Each band is one source row or column stretched, and each corner is one
/// source pixel — so the texel immediately outside the frame equals the texel
/// immediately inside it, which is what clamp-to-edge would have produced for
/// a standalone texture.
private func drawExtrusion(of image: UIImage, at topLeft: CGPoint, width: CGFloat) {
  guard let source = image.cgImage else { return }
  let w = CGFloat(source.width), h = CGFloat(source.height)

  // Source crop → destination rect, in the image's own top-left pixel space
  // and the page's top-left point space respectively.
  let bands: [(CGRect, CGRect)] = [
    (CGRect(x: 0, y: 0, width: 1, height: h),
      CGRect(x: topLeft.x - width, y: topLeft.y, width: width, height: h)),
    (CGRect(x: w - 1, y: 0, width: 1, height: h),
      CGRect(x: topLeft.x + w, y: topLeft.y, width: width, height: h)),
    (CGRect(x: 0, y: 0, width: w, height: 1),
      CGRect(x: topLeft.x, y: topLeft.y - width, width: w, height: width)),
    (CGRect(x: 0, y: h - 1, width: w, height: 1),
      CGRect(x: topLeft.x, y: topLeft.y + h, width: w, height: width)),
    (CGRect(x: 0, y: 0, width: 1, height: 1),
      CGRect(x: topLeft.x - width, y: topLeft.y - width, width: width, height: width)),
    (CGRect(x: w - 1, y: 0, width: 1, height: 1),
      CGRect(x: topLeft.x + w, y: topLeft.y - width, width: width, height: width)),
    (CGRect(x: 0, y: h - 1, width: 1, height: 1),
      CGRect(x: topLeft.x - width, y: topLeft.y + h, width: width, height: width)),
    (CGRect(x: w - 1, y: h - 1, width: 1, height: 1),
      CGRect(x: topLeft.x + w, y: topLeft.y + h, width: width, height: width)),
  ]

  for (crop, destination) in bands {
    guard let piece = source.cropping(to: crop) else { continue }
    UIImage(cgImage: piece).draw(in: destination)
  }
}

/// A 1x image of exactly `size` pixels.
///
/// The scale is pinned so a texture's point size equals its pixel size and the
/// tests can talk about one number.
private func makeImage(size: CGSize, draw: (CGContext) -> Void) -> UIImage {
  let format = UIGraphicsImageRendererFormat()
  format.scale = 1
  format.opaque = false
  return UIGraphicsImageRenderer(size: size, format: format).image { context in
    draw(context.cgContext)
  }
}

/// Whether a touch at `point`, in `control`'s own coordinates, is for `control`.
///
/// SpriteKit looks for the node on top at a point before any control is asked,
/// and `atPoint(_:)` is that search. Calling a control's press handling directly,
/// as the other tests do, leaves this step out.
@MainActor
func isTouched(_ control: SKNode, at point: CGPoint) -> Bool {
  let scene = SKScene(size: CGSize(width: 1000, height: 1000))
  control.position = CGPoint(x: 500, y: 500)
  scene.addChild(control)
  defer { control.removeFromParent() }

  let found = scene.atPoint(scene.convert(point, from: control))
  return found === control || found.inParentHierarchy(control)
}

/// How many lines of text `label` actually draws.
///
/// Counted from the rendered pixels rather than from `calculateAccumulatedFrame()`:
/// the reported frame is one line shorter than what appears on screen, which is
/// exactly the discrepancy the line-limit tests are about. Rows containing any
/// drawn pixel form one band per line, since the gaps between lines are empty.
func renderedLineCount(
  of label: SKLabelNode, canvas: CGSize = CGSize(width: 400, height: 300)) -> Int {
    let scene = SKScene(size: canvas)
    scene.anchorPoint = CGPoint(x: 0.5, y: 0.5)
    scene.addChild(label)
    guard let bitmap = renderOffscreen(scene, size: canvas) else { return -1 }

    var bands = 0
    var inBand = false
    for y in 0..<Int(canvas.height) {
      var hasInk = false
      for x in 0..<Int(canvas.width) where bitmap[x, y].3 > 8 {
        hasInk = true
        break
      }
      if hasInk, !inBand { bands += 1 }
      inBand = hasInk
    }
    return bands
  }

// MARK: - Rendered assertions

/// Assert that the rendered pixel at `x`, `y` — measured from the **top** left
/// — is `expected`.
func expectPixel(
  _ bitmap: Bitmap,
  atX x: Int,
  y: Int,
  toBe expected: UIColor,
  tolerance: Int = 4,
  describedAs description: String,
  line: UInt = #line) {
    var red: CGFloat = 0, green: CGFloat = 0, blue: CGFloat = 0, alpha: CGFloat = 0
    expected.getRed(&red, green: &green, blue: &blue, alpha: &alpha)
    let wanted = [red, green, blue, alpha].map { Int(($0 * 255).rounded()) }

    let (r, g, b, a) = bitmap[x, y]
    let got = [r, g, b, a].map(Int.init)

    let matches = zip(wanted, got).allSatisfy { abs($0 - $1) <= tolerance }
    expect(line: line, matches).to(
      beTrue(),
      description: "\(description) at (\(x), \(y)): expected \(wanted), got \(got)")
  }
