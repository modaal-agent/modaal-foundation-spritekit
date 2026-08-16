// Copyright (c) 2026 Modaal.dev
// Licensed under the MIT License. See LICENSE file for details.

import Combine
import ModaalSpriteKitSupport
import SpriteKit
import UIKit

/// A `Slider` driving a `ProgressBarNode`, plus three buttons.
///
/// The two are worth seeing together because they are the input and the
/// readout of the same number: the slider is `.adjustable` to VoiceOver and
/// draggable by a finger, the bar carries no trait at all because nothing
/// touches it. Dragging the slider sets the bar; the buttons set the bar and
/// move the slider to match, and that second path deliberately does **not**
/// notify — `setValue(_:notify:)` defaults to `notify: false` so seeding the
/// thumb from stored state does not echo back into whatever stored it.
///
/// The step buttons move the bar immediately; "Animate" runs it to full over
/// its `animationDuration`. During that run `progress` already reports the new
/// value, so the readout reads 100% while the fill is still travelling.
///
/// The slider and the bar are this page's only accessibility elements; the
/// labels are decoration.
final class ProgressScene: DemoScene {

  /// Both textures are horizontal strips with rounded ends, so only the left
  /// and right caps are held; the height is stretched from a few source rows.
  private static let trackCapInsets = UIEdgeInsets(top: 0, left: 6, bottom: 0, right: 6)
  private static let fillCapInsets = UIEdgeInsets(top: 0, left: 7, bottom: 0, right: 7)
  private static let barHeight: CGFloat = 20
  private static let maximumBarWidth: CGFloat = 480

  /// A value that is neither empty nor full, so the recorded screenshot shows
  /// a fill with both of its caps drawn.
  private static let initialProgress: CGFloat = 0.35

  /// The slider's rope has a ring at each end taking 48 pt of its 696 pt
  /// width, so those are the cap insets and everything between them stretches.
  /// Only `left` and `right` are held: the rope is drawn at the artwork's own
  /// 52 pt height, so there is no vertical stretch for a `top`/`bottom` inset
  /// to protect the rings from.
  private static let sliderTrackCapInsets = UIEdgeInsets(top: 0, left: 48, bottom: 0, right: 48)
  private static let sliderHeight: CGFloat = 56
  private static let sliderTrackHeight: CGFloat = 52
  private static let sliderThumbSize = CGSize(width: 44, height: 44)

  /// How far inside the rope the filled part sits. It is applied to the track
  /// height as well as the length, so 21 leaves a 10 pt band — about the width
  /// of the rope itself — and starts it inside the left ring.
  private static let sliderFillInset: CGFloat = 21

  private let bar: ProgressBarNode
  private let slider: Slider
  private let readout: ThemedLabel
  private let decrementButton: Button
  private let incrementButton: Button
  private let animateButton: Button

  init(size: CGSize) {
    bar = ProgressBarNode(
      trackTexture: GalleryArt.texture(GalleryArt.progressTrack),
      trackCapInsets: Self.trackCapInsets,
      fillTexture: GalleryArt.texture(GalleryArt.progressFill),
      fillCapInsets: Self.fillCapInsets,
      size: CGSize(width: Self.maximumBarWidth, height: Self.barHeight),
      fillInset: 3)
    bar.name = "progress.bar"
    bar.accessibilityLabel = "Download progress"
    bar.accessibilityIdentifier = "gallery.progress.bar"
    bar.setProgress(Self.initialProgress)

    // Drawn from artwork rather than from the three colours `Slider`'s other
    // initialiser takes, and from the same atlas the bar above it reads. The
    // rope carries no filled state of its own, so the fill borrows the bar's
    // texture — which is what `Slider.Fill` being a separate optional is for:
    // track and thumb come as a pair far more often than as a trio.
    slider = Slider(
      size: CGSize(width: Self.maximumBarWidth, height: Self.sliderHeight),
      trackTexture: GalleryArt.texture(GalleryArt.sliderTrack),
      trackCapInsets: Self.sliderTrackCapInsets,
      trackHeight: Self.sliderTrackHeight,
      fill: Slider.Fill(
        texture: GalleryArt.texture(GalleryArt.progressFill),
        capInsets: Self.fillCapInsets,
        inset: Self.sliderFillInset),
      thumbTexture: GalleryArt.texture(GalleryArt.sliderThumb),
      thumbSize: Self.sliderThumbSize,
      value: Self.initialProgress)
    slider.name = "progress.slider"
    slider.accessibilityLabel = "Download progress"
    slider.accessibilityIdentifier = "gallery.progress.slider"

    readout = ThemedLabel(
      "", font: .systemFont(ofSize: 15), color: SKColor(white: 1, alpha: 0.85))
    readout.name = "progress.readout"
    readout.verticalAlignmentMode = .center

    decrementButton = makeGalleryButton(
      title: "−10%", name: "progress.decrement",
      identifier: "gallery.progress.decrement", size: CGSize(width: 96, height: 40))
    incrementButton = makeGalleryButton(
      title: "+10%", name: "progress.increment",
      identifier: "gallery.progress.increment", size: CGSize(width: 96, height: 40))
    animateButton = makeGalleryButton(
      title: "Animate", name: "progress.animate",
      identifier: "gallery.progress.animate", size: CGSize(width: 116, height: 40))

    // The page id stays `progress` although the title has grown a control:
    // it is what the screenshot reference and every accessibility identifier
    // on this page are named after.
    super.init(size: size, title: "Slider & Progress", identifier: "progress")

    // One path from the slider to the bar, so a drag and a VoiceOver swipe
    // arrive the same way. `valuePublisher` replays on subscribe, which is
    // what seeds the bar and the readout here rather than a separate call.
    slider.valuePublisher
      .sink { [weak self] value in self?.showSliderValue(value) }
      .store(in: &cancellables)

    decrementButton.action = { [weak self] in self?.step(by: -0.1) }
    incrementButton.action = { [weak self] in self?.step(by: 0.1) }
    animateButton.action = { [weak self] in self?.animateToFull() }
  }

  override func buildContent() {
    addChild(bar)
    addChild(slider)
    addChild(readout)
    addChild(decrementButton)
    addChild(incrementButton)
    addChild(animateButton)
    updateReadout()
  }

  override func layoutContent(_ metrics: SceneMetrics) {
    let area = contentArea(metrics)

    // Narrower than the design width on a phone in portrait; both controls
    // re-lay rather than overflowing, which is what `ProgressBarNode.size` and
    // `Slider.setContentSize` are for.
    let width = min(Self.maximumBarWidth, area.width - 48)
    bar.size = CGSize(width: width, height: Self.barHeight)
    bar.position = CGPoint(x: area.midX, y: area.midY + 56)

    readout.position = CGPoint(x: area.midX, y: bar.position.y - 30)

    slider.setContentSize(
      CGSize(width: width, height: Self.sliderHeight),
      trackHeight: Self.sliderTrackHeight,
      thumbSize: Self.sliderThumbSize)
    slider.position = CGPoint(x: area.midX, y: readout.position.y - 46)

    let row = area.midY - 100
    decrementButton.position = CGPoint(x: area.midX - 116, y: row)
    incrementButton.position = CGPoint(x: area.midX, y: row)
    animateButton.position = CGPoint(x: area.midX + 126, y: row)
  }

  // MARK: - Private

  private var cancellables = Set<AnyCancellable>()

  /// The tenth the thumb was last in. Seeded from the initial value, so
  /// `valuePublisher`'s replay-on-subscribe does not sound a detent at build
  /// time — which would make every screenshot test click.
  private var lastDetent = Int((ProgressScene.initialProgress * 10).rounded())

  private func showSliderValue(_ value: CGFloat) {
    bar.setProgress(value)
    updateReadout()

    // A tick per tenth crossed, not per value emitted: a drag publishes every
    // intermediate value, and a sound on each would be a rattle. The buttons
    // set the thumb quietly, so they reach this only through the bar.
    let detent = Int((value * 10).rounded())
    if detent != lastDetent {
      lastDetent = detent
      GalleryAudio.play(.tap)
    }
  }

  private func step(by delta: CGFloat) {
    bar.setProgress(bar.progress + delta)
    // Quiet: the bar is already at the new value, so notifying would drive
    // `showSliderValue` and set it a second time.
    slider.setValue(bar.progress)
    updateReadout()
  }

  private func animateToFull() {
    // Deliberately reads `progress` straight after setting it: the readout
    // shows 100% while the fill is still moving, which is the property the
    // node's own spec pins.
    bar.setProgress(bar.progress >= 1 ? 0 : 1, animated: true)
    slider.setValue(bar.progress)
    updateReadout()
  }

  private func updateReadout() {
    readout.displayText = "\(Int((bar.progress * 100).rounded()))% — VoiceOver reads the same."
  }
}
