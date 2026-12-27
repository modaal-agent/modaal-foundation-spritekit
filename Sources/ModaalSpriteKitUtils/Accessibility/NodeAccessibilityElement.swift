// Copyright (c) 2026 Modaal.dev
// Licensed under the MIT License. See LICENSE file for details.

import SpriteKit
import UIKit

/// Stands in for an `SKNode` in the accessibility tree.
///
/// iOS keeps a strong reference to every element it hands to a reader. This
/// object is what it keeps instead of the node, and the node is held weakly, so
/// a node that was read is freed when the app lets go of it.
///
/// Everything is asked of the node at the time it is read: a label that
/// changes, a slider that moves and a node that is laid out again need no
/// update here. Once the node is gone the element reports nothing and is no
/// longer an accessibility element.
final class NodeAccessibilityElement: UIAccessibilityElement {

  private(set) weak var node: SKNode?

  init(node: SKNode, container: UIView) {
    self.node = node
    super.init(accessibilityContainer: container)
  }

  // MARK: - What it is

  // A node may also be described with the block setters of iOS 17, such as
  // `accessibilityLabelBlock`. The getters below answer with the block's value,
  // apart from the textual context and the expanded status. Never read a block
  // itself: iOS 26 and 27 do not implement the getters they declare for the
  // blocks of iOS 17, and calling one stops the app.

  override var isAccessibilityElement: Bool {
    get { node?.isAccessibilityElement ?? false }
    set { node?.isAccessibilityElement = newValue }
  }

  override var accessibilityLabel: String? {
    get { node?.accessibilityLabel }
    set { node?.accessibilityLabel = newValue }
  }

  override var accessibilityAttributedLabel: NSAttributedString? {
    get { current(node?.accessibilityAttributedLabel, for: node?.accessibilityLabel) }
    set { node?.accessibilityAttributedLabel = newValue }
  }

  override var accessibilityValue: String? {
    get { node?.accessibilityValue }
    set { node?.accessibilityValue = newValue }
  }

  override var accessibilityAttributedValue: NSAttributedString? {
    get { current(node?.accessibilityAttributedValue, for: node?.accessibilityValue) }
    set { node?.accessibilityAttributedValue = newValue }
  }

  override var accessibilityHint: String? {
    get { node?.accessibilityHint }
    set { node?.accessibilityHint = newValue }
  }

  override var accessibilityAttributedHint: NSAttributedString? {
    get { current(node?.accessibilityAttributedHint, for: node?.accessibilityHint) }
    set { node?.accessibilityAttributedHint = newValue }
  }

  override var accessibilityTraits: UIAccessibilityTraits {
    get { node?.accessibilityTraits ?? .none }
    set { node?.accessibilityTraits = newValue }
  }

  override var accessibilityLanguage: String? {
    get { node?.accessibilityLanguage }
    set { node?.accessibilityLanguage = newValue }
  }

  override var accessibilityUserInputLabels: [String]! {
    get { node?.accessibilityUserInputLabels ?? [] }
    set { node?.accessibilityUserInputLabels = newValue }
  }

  override var accessibilityAttributedUserInputLabels: [NSAttributedString]! {
    get { node?.accessibilityAttributedUserInputLabels ?? [] }
    set { node?.accessibilityAttributedUserInputLabels = newValue }
  }

  override var accessibilityTextualContext: UIAccessibilityTextualContext? {
    get { node?.accessibilityTextualContext }
    set { node?.accessibilityTextualContext = newValue }
  }

  // Xcode 16 is the first to know the property.
  #if compiler(>=6.0)
  @available(iOS 18.0, *)
  override var accessibilityExpandedStatus: UIAccessibility.ExpandedStatus {
    get { node?.accessibilityExpandedStatus ?? .unsupported }
    set { node?.accessibilityExpandedStatus = newValue }
  }
  #endif

  override var accessibilityRespondsToUserInteraction: Bool {
    get { node?.accessibilityRespondsToUserInteraction ?? false }
    set { node?.accessibilityRespondsToUserInteraction = newValue }
  }

  @available(iOS 17.0, *)
  override var accessibilityDirectTouchOptions: UIAccessibility.DirectTouchOptions {
    get { node?.accessibilityDirectTouchOptions ?? [] }
    set { node?.accessibilityDirectTouchOptions = newValue }
  }

  /// The identifier of a node type that adopts `UIAccessibilityIdentification`,
  /// or what a node's `accessibilityIdentifierBlock` gives. `SKNode` does not
  /// adopt the protocol, but every object answers its getter.
  override var accessibilityIdentifier: String? {
    get {
      let getter = #selector(getter: UIAccessibilityIdentification.accessibilityIdentifier)
      guard let node, node.responds(to: getter) else { return nil }
      return node.perform(getter)?.takeUnretainedValue() as? String
    }
    set { (node as? UIAccessibilityIdentification)?.accessibilityIdentifier = newValue }
  }

  // MARK: - Where it is

  /// The node's own frame, or the rect around its children when it has none.
  ///
  /// A bare `SKNode` that groups a control's parts reports an empty frame at its
  /// position. VoiceOver could not find it under a finger, and a UI test could
  /// not tap it.
  override var accessibilityFrame: CGRect {
    get {
      guard let node else { return .zero }
      let own = node.accessibilityFrame
      guard !own.hasArea else { return own }

      let around = node.parent?.screenRect(of: node.calculateAccumulatedFrame())
      guard let around, around.hasArea else { return .zero }
      return around
    }
    set { node?.accessibilityFrame = newValue }
  }

  override var accessibilityPath: UIBezierPath? {
    get { node?.accessibilityPath }
    set { node?.accessibilityPath = newValue }
  }

  /// The node's own point, or the middle of `accessibilityFrame` for a node that
  /// has no frame of its own and was not given a point.
  override var accessibilityActivationPoint: CGPoint {
    get {
      guard let node else { return .zero }
      let own = node.accessibilityFrame
      let point = node.accessibilityActivationPoint
      guard !own.hasArea, point == own.middle || !point.x.isFinite || !point.y.isFinite else {
        return point
      }
      return accessibilityFrame.middle
    }
    set { node?.accessibilityActivationPoint = newValue }
  }

  // MARK: - What it does

  // iOS offers an element the custom actions and rotors of everything it is
  // inside, and passes an escape, a magic tap or a scroll on to the element's
  // container until one handles it. The container of this element is the view,
  // so the nodes between the node and the view are asked here.

  override var accessibilityCustomActions: [UIAccessibilityCustomAction]? {
    get { collected(\.accessibilityCustomActions) }
    set { node?.accessibilityCustomActions = newValue }
  }

  override var accessibilityCustomRotors: [UIAccessibilityCustomRotor]? {
    get { collected(\.accessibilityCustomRotors) }
    set { node?.accessibilityCustomRotors = newValue }
  }

  override func accessibilityScroll(_ direction: UIAccessibilityScrollDirection) -> Bool {
    isHandled { $0.accessibilityScroll(direction) }
  }

  override func accessibilityPerformEscape() -> Bool {
    isHandled { $0.accessibilityPerformEscape() }
  }

  override func accessibilityPerformMagicTap() -> Bool {
    isHandled { $0.accessibilityPerformMagicTap() }
  }

  override func accessibilityActivate() -> Bool {
    node?.accessibilityActivate() ?? false
  }

  override func accessibilityIncrement() {
    node?.accessibilityIncrement()
  }

  override func accessibilityDecrement() {
    node?.accessibilityDecrement()
  }

  @available(iOS 17.0, *)
  override func accessibilityZoomIn(at point: CGPoint) -> Bool {
    node?.accessibilityZoomIn(at: point) ?? false
  }

  @available(iOS 17.0, *)
  override func accessibilityZoomOut(at point: CGPoint) -> Bool {
    node?.accessibilityZoomOut(at: point) ?? false
  }

  override func accessibilityElementDidBecomeFocused() {
    node?.accessibilityElementDidBecomeFocused()
  }

  override func accessibilityElementDidLoseFocus() {
    node?.accessibilityElementDidLoseFocus()
  }

  // MARK: - Private

  /// `text`, unless the node's own words have changed since it was assigned.
  ///
  /// UIKit keeps an assigned text with its attributes and answers with it. A
  /// node type that overrides the plain property is not asked, and VoiceOver
  /// takes the attributed text before the plain one.
  private func current(
    _ text: NSAttributedString?, for words: String?) -> NSAttributedString? {
      text?.string == words ? text : nil
    }

  /// What the node has, then what each node around it has.
  private func collected<Item>(_ items: (SKNode) -> [Item]?) -> [Item]? {
    let all = node?.selfAndAncestors.compactMap(items).flatMap { $0 } ?? []
    return all.isEmpty ? nil : all
  }

  /// Whether the node handled it, or else the nearest node around it that does.
  private func isHandled(by action: (SKNode) -> Bool) -> Bool {
    node?.selfAndAncestors.contains(where: action) ?? false
  }
}

// Xcode 16 is the first to take `@preconcurrency` here. The protocol names no
// actor; iOS reads the content on the main thread, like every other property.
#if compiler(>=6.0)
extension NodeAccessibilityElement: @preconcurrency AXCustomContentProvider {
  var accessibilityCustomContent: [AXCustomContent]! {
    get { (node as? AXCustomContentProvider)?.accessibilityCustomContent ?? [] }
    set { (node as? AXCustomContentProvider)?.accessibilityCustomContent = newValue }
  }
}
#endif

private extension CGRect {
  var middle: CGPoint { CGPoint(x: midX, y: midY) }

  /// Whether there is anything to point at. A scene presented before its view
  /// has a size converts through zero, and the rect comes back with NaN in it.
  var hasArea: Bool {
    !isEmpty && origin.x.isFinite && origin.y.isFinite && width.isFinite && height.isFinite
  }
}
