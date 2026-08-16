// Copyright (c) 2026 Modaal.dev
// Licensed under the MIT License. See LICENSE file for details.

import Combine
import ModaalSpriteKitUtils
import SpriteKit
import UIKit

/// Single-line text entry, as a real `UITextField` positioned over the scene.
///
/// A field drawn from sprites has to implement a caret, selection handles, a
/// keyboard accessory, autocorrect, dictation, the loupe and a VoiceOver
/// element. This node is instead a rectangle of scene geometry with a
/// `UITextField` held over it, placed through `screenRect(of:)` so it tracks
/// the node under any scale mode.
///
/// - **The overlay exists whenever the node is in a presented scene.** `text`
///   reads and writes the field, so the string has one representation rather
///   than a SpriteKit label mirroring the field.
/// - **The frame is re-derived on demand, not watched.** `syncOverlayFrame()`
///   is a plain method; call it from the scene's `didChangeSize(_:)` and after
///   any camera or layout move. The node installs no registry, no singleton and
///   no per-frame update hook.
/// - **The node does not move content out of the keyboard's way.** Which nodes
///   move, and by how much, depends on the scene's layout. Observe
///   `keyboardWillChangeFrameNotification`, read
///   `UIResponder.keyboardFrameEndUserInfoKey`, and move the scene content the
///   caller knows about; `docs/ModaalSpriteKitSupport.md` carries that recipe.
/// - **The node draws nothing.** Put a `NineSliceNode` behind it for a field
///   background, at whatever inset the art wants.
///
/// **Call `detachOverlay()` from the scene's `willMove(from view:)`.** The
/// overlay is a subview of the `SKView`, not of anything the scene owns, so
/// presenting a different scene leaves the field on screen over it, still
/// taking touches. SpriteKit does not report that transition to a node.
/// `removeFromParent()` also tears the overlay down, and `syncOverlayFrame()`
/// removes one whose node has left the presented scene, but a scene swap calls
/// neither. There is no `deinit` teardown either: a `deinit` is nonisolated and
/// cannot touch a main-actor `UIView` without a strict-concurrency violation.
///
/// VoiceOver and UI automation read the `UITextField`, as they do any UIKit
/// control in the view hierarchy. The node sets `isAccessibilityElement` to
/// `false` so one control does not become two stops; `accessibilityLabel` and
/// `accessibilityIdentifier` forward to the field.
public final class TextInputNode: SKSpriteNode, UIAccessibilityIdentification {

  /// The field's appearance and keyboard configuration, resolved by the caller
  /// from its theme.
  public struct Style {
    public var font: UIFont
    public var textColor: UIColor
    /// The caret and selection colour.
    public var tintColor: UIColor
    public var placeholderColor: UIColor
    /// Horizontal padding inside the field, in points — the inset that keeps
    /// the text off a `NineSliceNode` border drawn behind it.
    public var textInset: CGFloat
    public var keyboardType: UIKeyboardType
    public var returnKeyType: UIReturnKeyType

    public init(
      font: UIFont,
      textColor: UIColor,
      tintColor: UIColor,
      placeholderColor: UIColor,
      textInset: CGFloat = 8,
      keyboardType: UIKeyboardType = .default,
      returnKeyType: UIReturnKeyType = .done) {
        self.font = font
        self.textColor = textColor
        self.tintColor = tintColor
        self.placeholderColor = placeholderColor
        self.textInset = textInset
        self.keyboardType = keyboardType
        self.returnKeyType = returnKeyType
      }
  }

  // MARK: - Init

  public init(size: CGSize, style: Style, placeholder: String = "") {
    self.style = style
    self.placeholder = placeholder

    super.init(texture: nil, color: .clear, size: size)

    // The overlay is the accessibility element for this control — see the
    // class note.
    isAccessibilityElement = false
  }

  @available(*, unavailable)
  public required init?(coder aDecoder: NSCoder) {
    fatalError("init(coder:) has not been implemented")
  }

  // MARK: - API

  /// The field's contents.
  ///
  /// Readable and writable before the overlay exists: the value is held until
  /// the field is attached and seeds it then, so a caller can build a form with
  /// its stored values and present it afterwards.
  public var text: String {
    get { overlay?.text ?? pendingText }
    set {
      pendingText = newValue
      overlay?.text = newValue
    }
  }

  /// Emits on every keystroke, so a caller can validate as the player types
  /// rather than at the end.
  public var textPublisher: AnyPublisher<String, Never> {
    textSubject.eraseToAnyPublisher()
  }

  /// Emits once when editing ends, for callers that store the value at that
  /// point rather than on every keystroke.
  public var editingEndedPublisher: AnyPublisher<String, Never> {
    editingEndedSubject.eraseToAnyPublisher()
  }

  /// Raise the keyboard and put the caret in this field.
  ///
  /// Attaches the overlay first if the node is in a presented scene, so a
  /// caller that opens a form straight onto the keyboard does not have to sync
  /// the layout first.
  public func beginEditing() {
    syncOverlayFrame()
    overlay?.becomeFirstResponder()
  }

  /// Dismiss the keyboard.
  public func endEditing() {
    overlay?.resignFirstResponder()
  }

  /// Re-derive the overlay's frame from the node's current position, attaching
  /// or removing it as the node enters or leaves a presented scene.
  ///
  /// Call it from the scene's `didChangeSize(_:)` and after any camera or
  /// layout move. Cheap enough to call from a layout pass that runs twice.
  public func syncOverlayFrame() {
    guard let view = scene?.view else {
      tearDownOverlay()
      return
    }

    // A scene presented before its view has been laid out has zero size, and
    // converting through it divides by that: the rect comes back with NaN
    // components, and a NaN frame raises `CALayerInvalidGeometry`. Skip this
    // pass — the node stays attached to the scene, and the layout pass that
    // follows places the field.
    guard let frame = viewRect(in: view), frame.isFinite else { return }

    let field = overlay ?? attachOverlay(to: view)
    field.frame = frame
  }

  /// Take the field out of the view, keeping the node and its text.
  ///
  /// **Call this from the scene's `willMove(from view:)`.** Presenting another
  /// scene does not remove the outgoing scene's nodes, and this node's overlay
  /// is a subview of the `SKView`, not of anything the scene owns, so the field
  /// otherwise stays on screen over whatever is presented next, still taking
  /// touches. `removeFromParent()` also tears the overlay down, but it takes
  /// the node out of the scene with it, so a scene presented a second time
  /// comes back without its field.
  ///
  /// The next `syncOverlayFrame()` attaches a fresh field seeded with the text
  /// this one held.
  public func detachOverlay() {
    tearDownOverlay()
  }

  public override func removeFromParent() {
    tearDownOverlay()
    super.removeFromParent()
  }

  // MARK: - Accessibility

  /// Forwarded to the field, which is the element VoiceOver and UI automation
  /// actually see.
  public var accessibilityIdentifier: String? {
    didSet { overlay?.accessibilityIdentifier = accessibilityIdentifier }
  }

  public override var accessibilityLabel: String? {
    get { super.accessibilityLabel }
    set {
      super.accessibilityLabel = newValue
      overlay?.accessibilityLabel = newValue
    }
  }

  // MARK: - Internal seams

  /// The field. Internal so the spec can drive its control events and check it
  /// is released on teardown; not part of the public API.
  private(set) var overlay: UITextField?

  /// The node's rect in `view`'s coordinates.
  ///
  /// Round-tripped through `screenRect(of:)` rather than converted by hand: a
  /// subview's frame is in its superview's space, and `screenRect(of:)` is the
  /// conversion that accounts for the scene's scale mode. Arithmetic written
  /// here instead is correct under `.resizeFill` and wrong under `.aspectFit`.
  func viewRect(in view: SKView) -> CGRect? {
    let bounds = CGRect(origin: (anchorPoint * -1) * size, size: size)
    guard let onScreen = screenRect(of: bounds) else { return nil }
    return view.convert(onScreen, from: nil)
  }

  // MARK: - Private

  private let style: Style
  private let placeholder: String
  private var pendingText = ""
  private let textSubject = PassthroughSubject<String, Never>()
  private let editingEndedSubject = PassthroughSubject<String, Never>()

  private func attachOverlay(to view: SKView) -> UITextField {
    let field = UITextField()
    field.borderStyle = .none
    field.backgroundColor = .clear
    field.font = style.font
    field.textColor = style.textColor
    field.tintColor = style.tintColor
    field.keyboardType = style.keyboardType
    field.returnKeyType = style.returnKeyType
    field.text = pendingText
    field.accessibilityIdentifier = accessibilityIdentifier
    field.accessibilityLabel = accessibilityLabel

    field.attributedPlaceholder = NSAttributedString(
      string: placeholder,
      attributes: [.foregroundColor: style.placeholderColor, .font: style.font])

    // `UITextField` has no text-inset property. `leftView` and `rightView` are
    // the padding mechanism that does not require a subclass overriding
    // `textRect(forBounds:)`.
    let padding = UIView(
      frame: CGRect(x: 0, y: 0, width: style.textInset, height: style.font.lineHeight))
    field.leftView = padding
    field.leftViewMode = .always
    field.rightView = UIView(frame: padding.frame)
    field.rightViewMode = .always

    field.addAction(
      UIAction { [weak self, weak field] _ in
        guard let self, let field else { return }
        self.pendingText = field.text ?? ""
        self.textSubject.send(self.pendingText)
      },
      for: .editingChanged)
    field.addAction(
      UIAction { [weak self, weak field] _ in
        guard let self, let field else { return }
        self.pendingText = field.text ?? ""
        self.editingEndedSubject.send(self.pendingText)
      },
      for: .editingDidEnd)

    view.addSubview(field)
    overlay = field
    return field
  }

  private func tearDownOverlay() {
    guard let field = overlay else { return }
    // Keep the text: the node outlives its overlay across a scene change, so a
    // resize must not clear what the player typed.
    pendingText = field.text ?? pendingText
    field.removeFromSuperview()
    overlay = nil
  }
}

private extension CGRect {
  /// Whether every component is a real number.
  ///
  /// `CGRect.isNull` and `.isInfinite` do not cover NaN, which is what a
  /// conversion through a zero-sized scene produces.
  var isFinite: Bool {
    origin.x.isFinite && origin.y.isFinite && width.isFinite && height.isFinite
  }
}
