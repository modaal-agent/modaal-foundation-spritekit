// Copyright (c) 2026 Modaal.dev
// Licensed under the MIT License. See LICENSE file for details.

import CoreGraphics
import SpriteKit
import UIKit

public extension SKTexture {
  /// Draw a texture with Core Graphics at the given point size.
  ///
  /// Use this for artwork that is cheaper to generate than to ship — gradients,
  /// procedural backgrounds, dynamically coloured chrome. The drawing closure
  /// receives the pixel-space bounds (already multiplied by `scale`), the scale
  /// itself, and a bitmap context whose origin is top-left, matching UIKit's
  /// drawing convention rather than SpriteKit's bottom-left one.
  ///
  /// Returns `nil` when the size rounds down to zero pixels or the bitmap
  /// context cannot be created.
  ///
  /// Main thread only, and never per frame: rasterization is a blocking CPU
  /// draw plus a texture upload. Generate behind the loading gate and cache.
  static func draw(
    size: CGSize,
    scale: CGFloat = SKTexture.defaultDrawingScale,
    draw: (_ bounds: CGRect, _ scale: CGFloat, _ context: CGContext) -> Void) -> SKTexture? {
      let scaledSize = CGSize(
        width: ceil(size.width * scale),
        height: ceil(size.height * scale))
      let width = Int(scaledSize.width)
      let height = Int(scaledSize.height)
      guard width > 0, height > 0 else { return nil }

      let bytesPerPixel = 4
      let bytesPerRow = width * bytesPerPixel
      let bitsPerComponent = 8

      let bitmapRawData = UnsafeMutablePointer<UInt8>.allocate(capacity: bytesPerRow * height)
      bitmapRawData.initialize(repeating: 0, count: bytesPerRow * height)
      defer {
        bitmapRawData.deallocate()
      }

      guard let context = CGContext(
        data: bitmapRawData,
        width: width,
        height: height,
        bitsPerComponent: bitsPerComponent,
        bytesPerRow: bytesPerRow,
        space: CGColorSpaceCreateDeviceRGB(),
        bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue
      ) else {
        return nil
      }

      context.interpolationQuality = .high
      draw(CGRect(origin: .zero, size: scaledSize), scale, context)

      let data = Data(bytes: bitmapRawData, count: bytesPerRow * height)
      return SKTexture(
        data: data,
        size: scaledSize,
        rowLength: UInt32(bytesPerRow / bytesPerPixel),
        alignment: 0)
    }

  /// Redraw a `UIImage` at an exact point size, at native pixel density.
  ///
  /// `SKTexture(image:)` keeps the image's own scale, which silently produces
  /// a blurry or oversized sprite when the asset was authored at a different
  /// density than the screen. This resamples once, up front.
  ///
  /// Returns `nil` for images with no backing `CGImage` (symbol or CIImage
  /// backed instances) and for zero-pixel sizes.
  static func from(
    _ image: UIImage,
    size: CGSize,
    scale: CGFloat = SKTexture.defaultDrawingScale) -> SKTexture? {
      guard let cgImage = image.cgImage else {
        return nil
      }

      return draw(size: size, scale: scale) { bounds, _, context in
        context.scaleBy(x: 1, y: -1)
        context.translateBy(x: 0, y: -bounds.height)
        context.clear(bounds)
        context.draw(cgImage, in: bounds)
      }
    }

  /// The current display density, used as the default drawing scale.
  ///
  /// Read from the current trait collection rather than `UIScreen.main`, which
  /// is deprecated and wrong on external displays and Stage Manager. Falls
  /// back to `1` when there is no trait context (unit tests, background work).
  static var defaultDrawingScale: CGFloat {
    let scale = UITraitCollection.current.displayScale
    return scale > 0 ? scale : 1
  }
}

/// Round a value to a whole number of physical pixels.
///
/// Hairline separators and 1pt borders land on half-pixels once a layout is
/// scaled against a reference size, which the GPU renders as a soft grey
/// smear. Snapping the value to the pixel grid keeps the edge crisp.
public func roundToHairline(
  _ value: CGFloat,
  displayScale scale: CGFloat = SKTexture.defaultDrawingScale) -> CGFloat {
    guard scale > 0 else { return value }
    return (value * scale).rounded() / scale
  }

/// Round both components of a size to whole physical pixels.
public func roundToHairline(
  _ value: CGSize,
  displayScale scale: CGFloat = SKTexture.defaultDrawingScale) -> CGSize {
    .init(
      width: roundToHairline(value.width, displayScale: scale),
      height: roundToHairline(value.height, displayScale: scale))
  }
