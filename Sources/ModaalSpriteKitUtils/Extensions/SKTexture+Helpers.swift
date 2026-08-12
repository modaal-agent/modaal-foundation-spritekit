// Copyright (c) 2026 Modaal.dev
// Licensed under the MIT License. See LICENSE file for details.

import SpriteKit

/// A shared offscreen renderer for turning nodes into textures.
///
/// Rasterization needs an `SKView`, and allocating one per call is wasteful
/// when flattening a batch of nodes. This is a plain namespace around one
/// reusable view.
///
/// Main thread only. Rasterization is a synchronous GPU round-trip, so treat
/// it like image decoding: do it behind a loading gate, cache the result, and
/// keep it off the animation path.
public enum Renderer {
  /// The shared offscreen `SKView`.
  public static let shared = SKView()

  /// Rasterize a node's subtree.
  public static func texture(from node: SKNode) -> SKTexture? {
    shared.texture(from: node)
  }

  /// Rasterize the part of a node's subtree inside `crop`, expressed in the
  /// node's own coordinate space.
  public static func texture(from node: SKNode, crop: CGRect) -> SKTexture? {
    shared.texture(from: node, crop: crop)
  }
}

public extension SKTexture {
  /// A centred cut-out of the texture, optionally with rounded corners.
  ///
  /// Cropping to a fixed size lets one oversized background texture serve
  /// panels of several sizes without shipping a variant per panel. Rounding
  /// costs a second render pass, so pass `cornerRadius: 0` (the default) when
  /// square corners will do.
  ///
  /// Returns `nil` when the requested size is empty or rasterization fails.
  func cropped(to size: CGSize, cornerRadius: CGFloat = 0) -> SKTexture? {
    guard size.width > 0, size.height > 0 else { return nil }

    let container = SKSpriteNode(texture: self)
    let crop = CGRect(centeredOn: .zero, size: size)
    guard let croppedTexture = Renderer.texture(from: container, crop: crop) else {
      return nil
    }

    guard cornerRadius > 0 else {
      return croppedTexture
    }

    let roundedRect = SKShapeNode(rectOf: size, cornerRadius: cornerRadius)
    roundedRect.fillTexture = croppedTexture
    roundedRect.fillColor = .white
    roundedRect.strokeColor = .clear
    // Inset outwards by a point: `SKShapeNode.frame` is the path's tight
    // bounding box, and cropping to it exactly clips the outermost row of
    // antialiased corner pixels.
    return Renderer.texture(from: roundedRect, crop: roundedRect.frame.insetBy(dx: -1, dy: -1))
  }
}
