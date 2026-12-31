// Copyright (c) 2026 Modaal.dev
// Licensed under the MIT License. See LICENSE file for details.

import Foundation
import SpriteKit

/// Where an atlas lives and how to find it.
///
/// The `bundle` field is what this type adds over `SKTextureAtlas(named:)`.
/// That initializer resolves against `Bundle.main` and has no bundle-taking
/// overload, so an atlas compiled into a Swift package's resource bundle is
/// never found: the atlas comes back empty and every sprite draws as a red X.
/// Passing `.module` from the package that owns the artwork lets the artwork
/// ship in the same target as the code that uses it.
public struct AtlasDescriptor: Sendable {

  /// The atlas name, without page number or extension: `Sprites` finds
  /// `Sprites.1.json` and the page it names, then `Sprites.2.json`, and so on.
  public let name: String

  /// The bundle holding the pages and maps.
  public let bundle: Bundle

  /// The directory inside the bundle, if the resources were added with
  /// `.copy(...)` (which preserves the directory) rather than `.process(...)`.
  public let subdirectory: String?

  public init(name: String, bundle: Bundle, subdirectory: String? = "Atlases") {
    self.name = name
    self.bundle = bundle
    self.subdirectory = subdirectory
  }
}

/// A texture source that is not bound to the main bundle.
///
/// sourcery: CreateMock
public protocol TextureAtlasLoading {
  /// Read every page of an atlas and build its lookup table.
  ///
  /// Throws `TextureAtlasError`; never traps. The caller is a resource-loading
  /// step that has to finish and let the app continue whether the atlas loaded
  /// or not.
  func loadAtlas(_ descriptor: AtlasDescriptor) throws -> LoadedAtlas
}

/// A loaded atlas — one *or more* pages, plus the sprite table.
///
/// `Sendable` because loading is meant to happen off the main thread, behind
/// the splash gate, and the result then handed to the scenes. The table has no
/// mutable state after `init`, so crossing that boundary needs no
/// synchronization.
public protocol LoadedAtlas: AnyObject, Sendable {

  /// The atlas name, as asked for.
  var name: String { get }

  /// Every sprite in the atlas, across all its pages, normalized to
  /// extensionless.
  var textureNames: Set<String> { get }

  /// One texture per page, in page order.
  ///
  /// Hand these to `TexturePreloading.preload(textures:)` so the upload cost is
  /// paid behind the splash rather than on the frame that first draws a sprite.
  var pageTextures: [SKTexture] { get }

  /// **The primary accessor.** A node whose logical size is the sprite's
  /// authored size, with rotation and trim already applied inside it.
  ///
  /// Returns `nil` for a name the atlas does not have — never a wrong image.
  func spriteNode(for name: String) -> AtlasSpriteNode?

  /// The cheap path, valid only for sprites that are neither rotated nor
  /// trimmed.
  ///
  /// Returns `nil` for rotated or trimmed sprites — an `SKTexture` cannot
  /// express either — and `nil` for a name the atlas does not have. Use
  /// `spriteNode(for:)` when you do not know which kind you have; both
  /// accessors read the same table, so the choice is per sprite, not per atlas.
  func texture(named name: String) -> SKTexture?

  /// A sprite's map entry, for callers that need the geometry itself.
  func frame(for name: String) -> AtlasFrame?
}

/// A sprite vended by an atlas: a node of the sprite's **authored** size, with
/// the packing hidden inside it.
///
/// `SKTexture(rect:in:)` slices axis-aligned rects. SpriteKit exposes no
/// rotated variant and no texture-coordinate hook, so handing back a rotated
/// sprite as a texture would mean un-rotating its pixels into a texture of its
/// own: one texture per rotated sprite, no batching, and a second copy of the
/// page's memory. The other option, returning a descriptor for the caller to
/// apply, puts the rotation at every call site and draws the sprite sideways
/// wherever one omits it.
///
/// The rotation therefore lives one level down, on `imageNode`, and callers get
/// a node of the sprite's authored size at the default anchor. Setting
/// `zRotation`, `position` or `xScale` on this node composes normally, since
/// the packer's ∓90° is on the child.
public final class AtlasSpriteNode: SKNode {

  /// The size the artist drew, margin included — what to lay out against.
  ///
  /// Deliberately *not* the packed size: a trimmed sprite occupies less space
  /// on the page than it was drawn at, and laying out against the packed size
  /// would shift it by half its own margin.
  public let logicalSize: CGSize

  /// The sprite's name in the atlas.
  public let spriteName: String

  /// The child carrying the pixels.
  ///
  /// Exposed for tinting: artwork authored white-with-alpha is coloured with
  /// `color` + `colorBlendFactor = 1` rather than shipping one asset per
  /// colour, and that has to be set on the node that actually has the texture.
  /// `tint(_:blend:)` is the shorthand.
  public let imageNode: SKSpriteNode

  init(spriteName: String, logicalSize: CGSize, imageNode: SKSpriteNode) {
    self.spriteName = spriteName
    self.logicalSize = logicalSize
    self.imageNode = imageNode
    super.init()
    addChild(imageNode)
  }

  @available(*, unavailable)
  required init?(coder aDecoder: NSCoder) {
    fatalError("AtlasSpriteNode is vended by an atlas, not decoded from a scene file")
  }

  /// Tint the artwork, for sprites authored white-with-alpha.
  @discardableResult
  public func tint(_ color: SKColor, blend: CGFloat = 1) -> AtlasSpriteNode {
    imageNode.color = color
    imageNode.colorBlendFactor = blend
    return self
  }

  /// Draw the sprite at `size` instead of its authored size.
  ///
  /// Scales the wrapper rather than resizing the child, so a rotated or
  /// trimmed sprite keeps its geometry: setting the child's `size` directly
  /// would stretch the packed pixels and move the trim offset out from under
  /// the content.
  @discardableResult
  public func resize(to size: CGSize) -> AtlasSpriteNode {
    guard logicalSize.width > 0, logicalSize.height > 0 else { return self }
    xScale = size.width / logicalSize.width
    yScale = size.height / logicalSize.height
    return self
  }
}

// MARK: - Looking sprites up by a generated name

/// Sprite names come out of the packer as a generated
/// `enum <Atlas>Sprite: String`. Looking a sprite up through the enum turns a
/// rename or a deletion into a compile error, where a string literal turns it
/// into a lookup that returns `nil` at runtime.
extension LoadedAtlas {

  public func spriteNode<Name: RawRepresentable>(for name: Name) -> AtlasSpriteNode?
  where Name.RawValue == String {
    spriteNode(for: name.rawValue)
  }

  public func texture<Name: RawRepresentable>(named name: Name) -> SKTexture?
  where Name.RawValue == String {
    texture(named: name.rawValue)
  }

  public func frame<Name: RawRepresentable>(for name: Name) -> AtlasFrame?
  where Name.RawValue == String {
    frame(for: name.rawValue)
  }
}
