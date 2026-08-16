// Copyright (c) 2026 Modaal.dev
// Licensed under the MIT License. See LICENSE file for details.

import SpriteKit
import simd

/// A seamless texture repeated to fill an arbitrary frame.
///
/// A repeating texture tiles to any aspect ratio from one square art unit, so
/// a background covering several screen sizes and both orientations needs no
/// per-orientation artwork to draw, ship, or pick between at runtime. The
/// alternatives are rotating a symmetric image or shipping a portrait file and
/// a landscape file; both cost more art and more bytes.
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
/// - **The two paths agree bit for bit under `.linear`**, the `SKTexture`
///   default, at every scale measured: 1:1, 3.2x minified, 4x magnified.
///   Under **`.nearest` they agree only at 1:1**, where pixel centres land on
///   texel centres and both paths pick the same texel. Away from it they
///   diverge: mean absolute difference 23 of 255 at 3.2x minified and 2.5 at 4x
///   magnified, because the shader wraps one coordinate across a single quad
///   while the grid rasterizes a sprite per tile, and a pixel near a texel
///   boundary can round to either side. Pixel art drawn at its own size is
///   therefore identical whichever mode resolves; pixel art scaled under
///   `.nearest` is not, and should pick a path and keep it. This predates
///   atlas-frame support and is not caused by it — a standalone texture, an
///   upright frame and a rotated frame all measure the same.
///
/// ## Tiling an atlas frame under the shader
///
/// `.automatic` gives an atlas frame the sprite grid. Passing `.shader`
/// explicitly tiles the frame instead: the fragment shader maps the wrapped
/// coordinate back into the frame's rect on the page, so it samples the tile's
/// own pixels rather than whatever was packed beside them. For a frame the
/// packer turned, pass `frameOrientation: .rotatedClockwise`; the shader turns
/// it back as it samples, and `tileSize` still defaults to the artwork's
/// upright size.
///
/// It is not the automatic answer because it holds only under the conditions
/// below, none of which `.automatic` can check from an `SKTexture`.
///
/// - **A page that extrudes.** This is the load-bearing one. SpriteKit exposes
///   no wrap mode on `SKTexture`, so both paths wrap in the shader and then
///   sample the page; nothing clamps a sample to the frame's own rect, and a
///   coordinate landing within half a texel of the frame's edge filters in
///   whatever the packer put outside it. Extrusion makes that neighbouring
///   texel a copy of the frame's own edge, which is the value a standalone
///   texture would have got from clamp-to-edge. `atlaspack` writes 1 px of
///   extrusion and 2 px of padding by default.
/// - **Magnification is what exposes a missing extrusion**, not minification.
///   `TiledNodeSpec` measures the same 16 pt tile against its standalone
///   render: on a page packed without extrusion the worst channel error is 0
///   at 1:1, 79 of 255 at 1.5x and 155 of 255 at 4x, because wrapping only
///   lands a sample near the frame's edge once the tile is drawn larger than
///   its texels. Minified, samples land further inside the frame, not nearer
///   the edge. With 1 px of extrusion the fill is bit-identical to the
///   standalone one at every scale measured — 1:1, 3.2x minified, 4x
///   magnified.
/// - **`usesMipmaps` off**, the `SKTexture` default, for the reason the
///   standalone path already requires it: the coordinate discontinuity at a
///   tile boundary breaks derivative-based mip selection.
/// - **An untrimmed frame.** Trimming leaves no pixels on the page for the
///   sprite's transparent margin, and tiling has to reproduce that margin.
///   Nothing in the shader can recover pixels the packer did not write.
///   `LoadedAtlas.texture(named:)` returns `nil` for a trimmed frame, so this
///   is difficult to reach by accident.
///
/// What the naive alternative does is worth knowing, because it fails loudly
/// rather than subtly: wrapping `v_tex_coord` without the remap produces
/// coordinates spanning the **whole page**, so the fill draws the page's other
/// sprites and its filler. Measured on the spec's fixture, that is a solid
/// block of filler colour.
///
/// `isAccessibilityElement` stays `false`; a tiled background is decoration.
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

  /// How the artwork sits inside the texture's rect on its page.
  ///
  /// Both paths read it — the shader turns the coordinate as it samples, the
  /// grid turns each tile sprite — so the two keep producing the same fill.
  /// Leave it `.upright` for a standalone texture and for any frame the packer
  /// recorded as unrotated.
  public enum FrameOrientation: Sendable {
    /// The rect holds the artwork the way it was drawn.
    case upright
    /// The rect holds the artwork turned 90° clockwise, which is how a packer
    /// stores a frame it recorded as `rotated`. The rect is the transposed
    /// box, so `tileSize` defaults to the swapped size.
    case rotatedClockwise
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
    tilingMode: TilingMode = .automatic,
    frameOrientation: FrameOrientation = .upright) {
      self.texture = texture
      self.contentSize = size
      self.frameOrientation = frameOrientation

      // A rotated frame's rect is the transposed box, so `size()` reports the
      // artwork's height as its width. The default tile is the artwork's own
      // upright size, which is the number a caller laying out in points has.
      let packed = texture.size()
      let natural =
        frameOrientation == .rotatedClockwise
        ? CGSize(width: packed.height, height: packed.width)
        : packed
      let requested = tileSize ?? natural
      self.repeatSize = CGSize(
        width: requested.width > 0 ? requested.width : max(natural.width, 1),
        height: requested.height > 0 ? requested.height : max(natural.height, 1))

      switch tilingMode {
      case .shader, .spriteGrid:
        self.resolvedMode = tilingMode
      case .automatic:
        // An atlas frame gets the grid, even though the shader path now draws
        // one correctly. The shader path needs an extruded page, mipmaps off
        // and an untrimmed frame — see the type's documentation — and an
        // `SKTexture` reports none of the three. The grid needs none of them
        // either. Pass `.shader` explicitly where the conditions are known to
        // hold, which is where its single draw and uniform-only resize pay.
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

  /// The texture's rect on its page, as `origin.x, origin.y, width, height`.
  ///
  /// `(0, 0, 1, 1)` for a standalone texture, which is the case the shader
  /// selected for it does not read this at all.
  private(set) var frameRectUniform = SKUniform(
    name: "u_frame", vectorFloat4: .zero)

  // MARK: - Private

  private let texture: SKTexture
  private let frameOrientation: FrameOrientation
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
  private static let standaloneShaderSource = """
    void main() {
      vec2 tile = fract(v_tex_coord * u_tile_count + u_tile_phase);
      gl_FragColor = texture2D(u_texture, tile) * v_color_mix.a;
    }
    """

  /// The same wrap, in a frame's own coordinates.
  ///
  /// `v_tex_coord` spans the frame's rect across the quad rather than `0...1`,
  /// so it is normalized to the quad first, wrapped there, and mapped back
  /// into the rect to sample. Wrapping `v_tex_coord` directly is what samples
  /// the sprites packed beside this one.
  private static let frameShaderSource = """
    void main() {
      vec2 quad = (v_tex_coord - u_frame.xy) / u_frame.zw;
      vec2 tile = fract(quad * u_tile_count + u_tile_phase);
      gl_FragColor = texture2D(u_texture, u_frame.xy + tile * u_frame.zw)
        * v_color_mix.a;
    }
    """

  /// The frame wrap, for artwork the packer turned 90° clockwise.
  ///
  /// `tile` is in the artwork's upright coordinates, because `u_tile_count`
  /// and `u_tile_phase` are computed from the upright tile size. The stored
  /// image is that artwork turned clockwise, which sends an upright `(s, t)`
  /// to `(t, 1 - s)` in the frame's own rect — the inverse of the
  /// counter-clockwise recovery a loader applies to a `rotated` frame.
  private static let rotatedFrameShaderSource = """
    void main() {
      vec2 quad = (v_tex_coord - u_frame.xy) / u_frame.zw;
      vec2 tile = fract(quad * u_tile_count + u_tile_phase);
      vec2 turned = vec2(tile.y, 1.0 - tile.x);
      gl_FragColor = texture2D(u_texture, u_frame.xy + turned * u_frame.zw)
        * v_color_mix.a;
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
    let rect = texture.textureRect()
    frameRectUniform.vectorFloat4Value = vector_float4(
      Float(rect.minX), Float(rect.minY), Float(rect.width), Float(rect.height))

    // The standalone source is kept rather than folded into the frame one at
    // `u_frame = (0, 0, 1, 1)`. The two are equivalent arithmetically, and the
    // shorter one is both four operations cheaper per fragment and free of the
    // divide, whose rounding would move pixels that are already committed as
    // screenshot references.
    let source: String
    switch (frameOrientation, Self.isStandalone(texture)) {
    case (.rotatedClockwise, _):
      source = Self.rotatedFrameShaderSource
    case (.upright, true):
      source = Self.standaloneShaderSource
    case (.upright, false):
      source = Self.frameShaderSource
    }

    let shader = SKShader(source: source)
    shader.uniforms = [tileCountUniform, tilePhaseUniform, frameRectUniform]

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
    let isTurned = frameOrientation == .rotatedClockwise
    while tiles.count < required {
      let sprite = SKSpriteNode(texture: texture)
      if isTurned {
        // Recovery is counter-clockwise, the same `+π/2` a loader applies to a
        // `rotated` frame. Anchored at the centre so the turn happens inside
        // the cell rather than swinging the tile out of it.
        sprite.anchorPoint = CGPoint(x: 0.5, y: 0.5)
        sprite.zRotation = .pi / 2
      } else {
        sprite.anchorPoint = .zero
      }
      crop.addChild(sprite)
      tiles.append(sprite)
    }

    guard required > 0 else { return }

    // A turned sprite is sized in the packed orientation, its own pixels, and
    // the rotation puts that box back over the cell. Sizing it to the cell
    // instead would stretch the artwork to the wrong aspect ratio.
    let tileDrawSize =
      isTurned
      ? CGSize(width: repeatSize.height, height: repeatSize.width)
      : repeatSize

    var index = 0
    for row in firstRow...lastRow {
      for column in firstColumn...lastColumn {
        let sprite = tiles[index]
        sprite.size = tileDrawSize
        let corner = CGPoint(
          x: CGFloat(column) * repeatSize.width,
          y: CGFloat(row) * repeatSize.height)
        sprite.position =
          isTurned
          ? CGPoint(
            x: corner.x + repeatSize.width / 2,
            y: corner.y + repeatSize.height / 2)
          : corner
        index += 1
      }
    }
  }
}
