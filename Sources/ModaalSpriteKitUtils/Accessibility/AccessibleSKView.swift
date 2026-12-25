// Copyright (c) 2026 Modaal.dev
// Licensed under the MIT License. See LICENSE file for details.

import SpriteKit
import UIKit

/// An `SKView` that lists its scene's accessibility elements itself.
///
/// A plain `SKView` hands iOS the scene and its nodes. VoiceOver, a UI test and
/// every other reader of the element tree then sees every node of the scene,
/// most of them as groups without a name, and iOS keeps a strong reference to
/// each object it has handed out until something reads the elements again. A
/// scene that was read therefore stays in memory after the next one is
/// presented, and a leak check that runs in between reports it.
///
/// This view lists what a player can use, through small stand-in elements that
/// hold their node weakly:
///
/// - **Nodes that are accessibility elements**, in reading order: rows from top
///   to bottom, each from its leading edge. A node inside another element is
///   part of that element and is not listed beside it.
/// - **What a node was given, where it has `accessibilityElements`**, in that
///   order and in place of what its children would add. Give the scene a list to
///   set the reading order yourself, and a node an empty one to keep everything
///   inside it out.
/// - **Nothing that is hidden.** A hidden node and a node at alpha 0 are left
///   out together with their children. So is a node whose class overrides
///   `accessibilityElementsHidden` to answer `true`; assigning that property
///   does nothing for an `SKNode`, because SpriteKit answers it itself once iOS
///   reads the elements.
/// - **Only the panel, while a modal one is up.** When a visible node has
///   `accessibilityViewIsModal`, as `ModalOverlayNode` in
///   `ModaalSpriteKitSupport` does, only the elements inside it are listed. With
///   several, the one drawn on top counts.
/// - **The view's own subviews**, such as a text field held over the scene. A
///   subview lies above everything SpriteKit draws, so a modal node covers none.
///
/// The list is made anew on every read, so it is never out of date. Assigning
/// the view's own `accessibilityElements` replaces it, for the next scenes too,
/// until `nil` is assigned. Setting `isAccessibilityElement` makes the whole view
/// one element, as it does for any `UIView`.
///
/// Post `UIAccessibility.Notification.layoutChanged` when the set of elements
/// changes and `.screenChanged` when a new scene is up. The list is right
/// without it, but VoiceOver looks at it again only when it is told to.
open class AccessibleSKView: SKView {

  // MARK: - Accessibility

  open override var accessibilityElements: [Any]? {
    get { assignedElements ?? listedElements() }
    set { assignedElements = newValue }
  }

  /// The element that stands in for `node` in this view's list.
  ///
  /// `SKNode.accessibilityStandIn` gives the same element without the view.
  ///
  /// A node keeps the same element between reads, which is what lets VoiceOver
  /// keep its place while the scene changes around it.
  public func accessibilityElement(for node: SKNode) -> UIAccessibilityElement {
    if let known = standIns.object(forKey: node) { return known }

    let element = NodeAccessibilityElement(node: node, container: self)
    standIns.setObject(element, forKey: node)
    return element
  }

  // Xcode 16 is the first to know the method.
  #if compiler(>=6.0)
  /// The element under a finger: the one drawn on top.
  ///
  /// UIKit takes the first element of the list that contains the point. In a
  /// game that is often the playfield, which would keep VoiceOver from finding
  /// a button in front of it, and a UI test from tapping one.
  @available(iOS 18.0, *)
  open override func accessibilityHitTest(_ point: CGPoint, event: UIEvent?) -> Any? {
    guard !isAccessibilityElement, assignedElements == nil else {
      return super.accessibilityHitTest(point, event: event)
    }
    guard self.point(inside: point, with: event) else { return nil }

    for overlay in overlays.reversed() {
      let hit = overlay.accessibilityHitTest(convert(point, to: overlay), event: event)
      if let hit = hit as? NSObject, hit.isAccessibilityElement { return hit }
    }

    // The conversion `screenRect(of:)` makes, so the point and the frames are in
    // the same coordinates.
    let onScreen = convert(point, to: nil)
    return elementGroups()
      .joined()
      .filter { $0.element.isFound(at: onScreen) }
      .max { $0.node.isDrawn(before: $1.node) }?
      .element
  }
  #endif

  // MARK: - Private

  /// An element of the list and the node it stands in for. An element that a
  /// node was given, and that is no node itself, has the node it was given to.
  private typealias Listed = (element: NSObject, node: SKNode)

  private var assignedElements: [Any]?

  /// Weak keys, and each element holds its node weakly too: nothing in here
  /// keeps a node alive.
  private let standIns = NSMapTable<SKNode, NodeAccessibilityElement>.weakToStrongObjects()

  private func listedElements() -> [Any] {
    let groups = elementGroups().map { $0.map(\.element) }
    // A list given to a node may name a subview, which then has its place there.
    let placed = Set(groups.joined().map { ObjectIdentifier($0) })
    let others = overlays.filter { !placed.contains(ObjectIdentifier($0)) }
    return inReadingOrder(groups + others.map { [$0] }, frame: \.accessibilityFrame)
  }

  /// The visible subviews, back to front.
  private var overlays: [UIView] {
    subviews.filter(\.isReadable)
  }

  /// The scene's elements. Each is a group of its own, except that everything
  /// a node was given is one group, which keeps its order.
  private func elementGroups() -> [[Listed]] {
    guard let scene else { return [] }

    // Each once: a list can name an element twice, while iOS asks for the one
    // index of an element, and it can name a node that contains the list.
    var visited: Set<ObjectIdentifier> = []
    func isNew(_ object: NSObject) -> Bool {
      visited.insert(ObjectIdentifier(object)).inserted
    }

    func groups(in node: SKNode) -> [[Listed]] {
      guard node.isReadable, isNew(node) else { return [] }
      guard !node.isAccessibilityElement else {
        return [[(accessibilityElement(for: node), node)]]
      }
      guard let given = node.accessibilityElements else {
        return node.children.flatMap { groups(in: $0) }
      }

      let group = given.flatMap { item -> [Listed] in
        switch (item as? NodeAccessibilityElement)?.node ?? item {
        case let listed as SKNode:
          guard listed.isShown(in: scene) else { return [] }
          return inReadingOrder(groups(in: listed)) { $0.element.accessibilityFrame }
        case let subview as UIView where !subview.isReadable:
          return []
        case let element as NSObject:
          return isNew(element) ? [(element, node)] : []
        default:
          return []
        }
      }
      return group.isEmpty ? [] : [group]
    }

    return groups(in: topmostModalNode(in: scene) ?? scene)
  }

  /// The visible modal node that is drawn on top of the others.
  private func topmostModalNode(in scene: SKScene) -> SKNode? {
    var modalNodes: [SKNode] = []
    func collect(_ node: SKNode) {
      guard node.isReadable else { return }

      if node.accessibilityViewIsModal { modalNodes.append(node) }
      node.children.forEach(collect)
    }

    collect(scene)
    return modalNodes.max { $0.isDrawn(before: $1) }
  }

  /// Rows from top to bottom, each from its leading edge. A group has the place
  /// of the rect around it and stays together.
  ///
  /// Two groups share a row when each one's middle lies within the other's
  /// height. Comparing the tops alone would split a row whose controls differ
  /// by a point or two, and testing one direction only would put everything
  /// beside a tall element into that element's row.
  private func inReadingOrder<Item>(_ groups: [[Item]], frame: (Item) -> CGRect) -> [Item] {
    var rows: [[(group: [Item], frame: CGRect)]] = []

    let framed = groups.map { (group: $0, frame: CGRect(around: $0.map(frame))) }
    for item in framed.sorted(by: { $0.frame.minY < $1.frame.minY }) {
      if let first = rows.last?.first?.frame, first.sharesRow(with: item.frame) {
        rows[rows.count - 1].append(item)
      } else {
        rows.append([item])
      }
    }

    let isRightToLeft = effectiveUserInterfaceLayoutDirection == .rightToLeft
    return rows.flatMap { row -> [Item] in
      row
        .sorted { isRightToLeft ? $0.frame.maxX > $1.frame.maxX : $0.frame.minX < $1.frame.minX }
        .flatMap(\.group)
    }
  }
}

// MARK: -

extension SKNode {
  /// The node, then each node around it up to the scene.
  var selfAndAncestors: UnfoldFirstSequence<SKNode> {
    sequence(first: self, next: \.parent)
  }
}

private extension SKNode {
  /// Whether a reader may find this node or anything inside it.
  var isReadable: Bool {
    !isHidden && alpha > 0 && !accessibilityElementsHidden
  }

  /// Whether the node is in `scene` and nothing around it is hidden. A node that
  /// is found from the scene down needs no such check; one that a list names
  /// does.
  func isShown(in scene: SKScene) -> Bool {
    self.scene === scene && selfAndAncestors.allSatisfy(\.isReadable)
  }

  /// Whether SpriteKit draws this node before `other`, so that `other` is on
  /// top: at a smaller sum of the `zPosition`s down to it, or earlier in the tree
  /// where the sums are equal.
  func isDrawn(before other: SKNode) -> Bool {
    let height = drawingHeight
    let otherHeight = other.drawingHeight
    guard height == otherHeight else { return height < otherHeight }

    return placeInTree.lexicographicallyPrecedes(other.placeInTree)
  }

  private var drawingHeight: CGFloat {
    selfAndAncestors.reduce(0) { $0 + $1.zPosition }
  }

  private var placeInTree: [Int] {
    selfAndAncestors.reversed().compactMap { $0.parent?.children.firstIndex(of: $0) }
  }
}

private extension UIView {
  /// Whether a reader may find this view or anything inside it.
  var isReadable: Bool {
    !isHidden && alpha > 0 && !accessibilityElementsHidden
  }
}

private extension NSObject {
  /// Whether a finger at `point` is on this element: within its path when it has
  /// one, within its frame otherwise.
  @MainActor
  func isFound(at point: CGPoint) -> Bool {
    isAccessibilityElement
      && (accessibilityPath?.contains(point) ?? accessibilityFrame.contains(point))
  }
}

private extension CGRect {
  /// The rect around those of `frames` that have a size.
  init(around frames: [CGRect]) {
    let sized = frames.filter { !$0.isEmpty }
    self = sized.dropFirst().reduce(sized.first ?? .zero) { $0.union($1) }
  }

  func sharesRow(with other: CGRect) -> Bool {
    (minY...maxY).contains(other.midY) && (other.minY...other.maxY).contains(midY)
  }
}
