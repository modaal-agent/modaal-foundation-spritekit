// Copyright (c) 2026 Modaal.dev
// Licensed under the MIT License. See LICENSE file for details.

import SpriteKit
import simd

/// A seamless texture repeated to fill an arbitrary frame.
///
/// This is the answer to background art that has to cover several screen sizes
/// and both orientations. A repeating texture tiles to any aspect ratio from
/// one square art unit, so there is no per-orientation artwork to draw, ship,
/// or pick between at runtime — which is a different and cheaper answer than
/// rotating a symmetric image or shipping a portrait file and a landscape file.
///
/// The content is centred on the node's origin, and the **tile phase is
/// anchored at that origin**: growing the node adds tiles at its edges instead
/// of shifting every tile already drawn, so a background that re-lays on
/// rotation does not appear to slide.
///
/// ## Tiling, seams and filtering
///
/// - **The art must be seamless.** Repetition wraps the sampling coordinate,
///   and linear filtering interpolates across the wrap point. Opposite edges
///   that match render invisibly; edges that do not draw a hard line at every
///   tile boundary. Rendering a 2×2 grid and looking at the two interior seams
///   is the check.
/// - **Leave `usesMipmaps` off** (the `SKTexture` default). The coordinate
///   discontinuity at a tile boundary breaks derivative-based mip selection,
///   which draws a one-texel grid over the whole fill.
/// - **`.nearest` filtering behaves identically on both paths**, so pixel art
///   tiles the same way whichever mode resolves.
///
/// Not an accessibility element: a background is decoration.
public final class TiledNode: SKNode {

  /// How the repetition is drawn.
  public enum TilingMode {
    /// Pick per texture: `.shader` for a standalone texture, `.spriteGrid` for
    /// an atlas frame.
    case automatic
    /// One sprite and a fragment shader that wraps the sampling coordinate.
    case shader
    /// A clipped grid of sprites sharing the one texture.
    case spriteGrid
  }

  /// The filled size, in points. Setting it re-tiles.
  public var size: CGSize {
    get { contentSize }
    set {
      guard newValue != contentSize else { return }
      contentSize = newValue
      layoutTiles()
    }
  }

  /// The size one repetition covers, in points. Defaults to the texture's own
  /// point size.
  public var tileSize: CGSize {
    get { repeatSize }
    set {
      guard newValue != repeatSize, newValue.width > 0, newValue.height > 0 else { return }
      repeatSize = newValue
      layoutTiles()
    }
  }

  /// Which path is actually drawing — always `.shader` or `.spriteGrid`, never
  /// `.automatic`.
  public private(set) var resolvedMode: TilingMode

  public init(
    texture: SKTexture,
    size: CGSize,
    tileSize: CGSize? = nil,
    tilingMode: TilingMode = .automatic) {
      self.texture = texture
      self.contentSize = size

      let natural = texture.size()
      let requested = tileSize ?? natural
      self.repeatSize = CGSize(
        width: requested.width > 0 ? requested.width : max(natural.width, 1),
        height: requested.height > 0 ? requested.height : max(natural.height, 1))

      switch tilingMode {
      case .shader, .spriteGrid:
        self.resolvedMode = tilingMode
      case .automatic:
        // An atlas frame gets the grid. Under the shader, `v_tex_coord` spans
        // the frame's sub-rect of the page, so wrapping the coordinate samples
        // whatever was packed next to it: remapping through `textureRect()`
        // is possible, but linear filtering still bleeds the neighbour at the
        // sub-rect edge unless the packer guarantees per-frame padding. The
        // grid has no such edge, so it is the right automatic answer — pass
        // `.shader` explicitly to override.
        self.resolvedMode = Self.isStandalone(texture) ? .shader : .spriteGrid
      }

      super.init()

      switch resolvedMode {
      case .shader, .automatic:
        buildShaderSprite()
      case .spriteGrid:
        buildGridContainer()
      }
      layoutTiles()
    }

  @available(*, unavailable)
  public required init?(coder aDecoder: NSCoder) {
    fatalError("init(coder:) has not been implemented")
  }

  // MARK: - Test seams

  /// The sprites the grid path is currently drawing. Empty on the shader path.
  private(set) var tiles = [SKSpriteNode]()

  /// How many repetitions the shader covers the fill with, on each axis.
  private(set) var tileCountUniform = SKUniform(
    name: "u_tile_count", vectorFloat2: .zero)

  /// Where tile boundaries fall relative to the fill's lower-left corner,
  /// in tiles.
  private(set) var tilePhaseUniform = SKUniform(
    name: "u_tile_phase", vectorFloat2: .zero)

  // MARK: - Private

  private let texture: SKTexture
  private var contentSize: CGSize
  private var repeatSize: CGSize

  private var shaderSprite: SKSpriteNode?
  private var cropNode: SKCropNode?
  private var maskSprite: SKSpriteNode?

  /// `fract` is what makes this tile: the sampling coordinate wraps back to
  /// the start of the texture at every tile boundary. The phase term puts
  /// those boundaries at multiples of the tile size from the node's origin
  /// rather than from the fill's corner, which is what keeps the pattern
  /// still while the fill resizes.
  private static let shaderSource = """
    void main() {
      vec2 tile = fract(v_tex_coord * u_tile_count + u_tile_phase);
      gl_FragColor = texture2D(u_texture, tile) * v_color_mix.a;
    }
    """

  /// A texture that owns its whole image, rather than naming a rect inside a
  /// packed page.
  private static func isStandalone(_ texture: SKTexture) -> Bool {
    let rect = texture.textureRect()
    let epsilon: CGFloat = 1e-6
    return abs(rect.minX) < epsilon
      && abs(rect.minY) < epsilon
      && abs(rect.width - 1) < epsilon
      && abs(rect.height - 1) < epsilon
  }

  private func buildShaderSprite() {
    let shader = SKShader(source: Self.shaderSource)
    shader.uniforms = [tileCountUniform, tilePhaseUniform]

    let sprite = SKSpriteNode(texture: texture)
    sprite.shader = shader
    addChild(sprite)
    shaderSprite = sprite
  }

  private func buildGridContainer() {
    let mask = SKSpriteNode(color: .white, size: contentSize)
    let crop = SKCropNode()
    crop.maskNode = mask
    addChild(crop)

    cropNode = crop
    maskSprite = mask
  }

  private func layoutTiles() {
    switch resolvedMode {
    case .spriteGrid:
      layoutGrid()
    case .shader, .automatic:
      layoutShader()
    }
  }

  /// A resize on this path is two uniform writes and a sprite resize — no node
  /// is created or destroyed, which is why it is the default for full-screen
  /// and scrolling backgrounds.
  private func layoutShader() {
    shaderSprite?.size = contentSize
    tileCountUniform.vectorFloat2Value = vector_float2(
      Float(contentSize.width / repeatSize.width),
      Float(contentSize.height / repeatSize.height))
    // The fill's lower-left corner, measured in tiles from the node's origin.
    tilePhaseUniform.vectorFloat2Value = vector_float2(
      Float(-contentSize.width / 2 / repeatSize.width),
      Float(-contentSize.height / 2 / repeatSize.height))
  }

  private func layoutGrid() {
    guard let crop = cropNode else { return }
    maskSprite?.size = contentSize

    let rect = CGRect(
      x: -contentSize.width / 2,
      y: -contentSize.height / 2,
      width: contentSize.width,
      height: contentSize.height)

    // Tile indices are absolute multiples of the tile size from the node's
    // origin, so the same tile keeps the same position as the fill grows; the
    // partial tiles at the edges are what the crop removes.
    let firstColumn = Int(floor(rect.minX / repeatSize.width))
    let lastColumn = Int(ceil(rect.maxX / repeatSize.width)) - 1
    let firstRow = Int(floor(rect.minY / repeatSize.height))
    let lastRow = Int(ceil(rect.maxY / repeatSize.height)) - 1

    let columns = max(0, lastColumn - firstColumn + 1)
    let rows = max(0, lastRow - firstRow + 1)
    let required = columns * rows

    while tiles.count > required {
      tiles.removeLast().removeFromParent()
    }
    while tiles.count < required {
      let sprite = SKSpriteNode(texture: texture)
      sprite.anchorPoint = .zero
      crop.addChild(sprite)
      tiles.append(sprite)
    }

    guard required > 0 else { return }

    var index = 0
    for row in firstRow...lastRow {
      for column in firstColumn...lastColumn {
        let sprite = tiles[index]
        sprite.size = repeatSize
        sprite.position = CGPoint(
          x: CGFloat(column) * repeatSize.width,
          y: CGFloat(row) * repeatSize.height)
        index += 1
      }
    }
  }
}
