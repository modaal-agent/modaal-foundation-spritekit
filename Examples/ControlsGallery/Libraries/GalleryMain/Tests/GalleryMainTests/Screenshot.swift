// Copyright (c) 2026 Modaal.dev
// Licensed under the MIT License. See LICENSE file for details.

// Screenshot verification against committed reference PNGs.
//
// Rendering uses `SKRenderer` with an explicit Metal texture, so the pixel
// dimensions are exactly the requested size no matter which simulator runs
// the suite — `SKView.texture(from:)` would multiply by the simulated
// device's screen scale and tie the references to one device model.
//
// References live in `ReferenceScreenshots/` next to this file, resolved
// through `#filePath`: a simulator test process runs as the host user and can
// read and write the working tree directly, so there is no bundle-resource
// plumbing and record mode writes straight back into the repository.
//
// Comparison decodes both sides into the same RGBA8 layout — PNG encoder
// differences can never fail a test — and tolerates a small per-channel delta
// plus a bounded fraction of differing pixels: text antialiasing drifts
// across OS releases, geometry must not.
//
// Record mode: TEST_RUNNER_RECORD_SCREENSHOTS=1 (xcodebuild forwards
// `TEST_RUNNER_`-prefixed variables into the test process). Recording
// rewrites the reference and *fails* the test, so a CI job accidentally left
// in record mode cannot go green.

import CoreGraphics
import Foundation
import ImageIO
import Metal
import SpriteKit
import UniformTypeIdentifiers

/// Renders `scene` at `size` (in pixels) and compares it to the committed
/// reference `<name>.png`. Returns `nil` on a match and a failure description
/// otherwise, so specs assert with `expect(verifyScreenshot(…)).to(beNil())`
/// and a failure prints its reason.
func verifyScreenshot(
  of scene: SKScene,
  size: CGSize,
  named name: String,
  maxChannelDelta: Int = 8,
  maxDifferingPixelFraction: Double = 0.01,
  sourceFilePath: String = #filePath) -> String? {
    let referenceURL = URL(fileURLWithPath: sourceFilePath)
      .deletingLastPathComponent()
      .appendingPathComponent("ReferenceScreenshots")
      .appendingPathComponent("\(name).png")
    let recordCommand =
      "TEST_RUNNER_RECORD_SCREENSHOTS=1 Examples/ControlsGallery/Scripts/test.sh"

    guard let rendered = render(scene: scene, size: size) else {
      return "Could not render '\(name)' offscreen (no Metal device?)."
    }

    if ProcessInfo.processInfo.environment["RECORD_SCREENSHOTS"] == "1" {
      do {
        try write(image: rendered, to: referenceURL)
      } catch {
        return "Could not record reference to \(referenceURL.path): \(error)"
      }
      return "Recorded \(referenceURL.lastPathComponent); "
        + "re-run without TEST_RUNNER_RECORD_SCREENSHOTS to verify."
    }

    guard FileManager.default.fileExists(atPath: referenceURL.path) else {
      return "No reference screenshot at \(referenceURL.path). "
        + "Record one with: \(recordCommand)"
    }
    guard let reference = readImage(from: referenceURL) else {
      return "Could not decode the reference at \(referenceURL.path)."
    }

    guard reference.width == rendered.width,
          reference.height == rendered.height else {
      return "Size mismatch for '\(name)': rendered "
        + "\(rendered.width)×\(rendered.height), reference "
        + "\(reference.width)×\(reference.height). Re-record with: \(recordCommand)"
    }

    guard let renderedBytes = rgbaBytes(of: rendered),
          let referenceBytes = rgbaBytes(of: reference) else {
      return "Could not decode '\(name)' into RGBA8 for comparison."
    }

    let pixelCount = rendered.width * rendered.height
    var differing = 0
    for pixel in 0..<pixelCount {
      let offset = pixel * 4
      for channel in 0..<4 {
        let delta = abs(
          Int(renderedBytes[offset + channel]) - Int(referenceBytes[offset + channel]))
        if delta > maxChannelDelta {
          differing += 1
          break
        }
      }
    }

    let fraction = Double(differing) / Double(pixelCount)
    guard fraction <= maxDifferingPixelFraction else {
      return String(
        format: "'%@' drifted from its reference: %.2f%% of pixels differ "
          + "(allowed %.2f%%). If the change is intended, re-record with: %@",
        name, fraction * 100, maxDifferingPixelFraction * 100, recordCommand)
    }
    return nil
  }

/// Whether `<name>.png` is committed under `ReferenceScreenshots/`.
///
/// Separate from `verifyScreenshot` so the catalog can assert that a page
/// brought its reference with it, without rendering anything.
func referenceScreenshotExists(named name: String, sourceFilePath: String = #filePath)
  -> Bool {
    let url = URL(fileURLWithPath: sourceFilePath)
      .deletingLastPathComponent()
      .appendingPathComponent("ReferenceScreenshots")
      .appendingPathComponent("\(name).png")
    return FileManager.default.fileExists(atPath: url.path)
  }

// MARK: - Rendering

func render(scene: SKScene, size: CGSize) -> CGImage? {
  guard let device = MTLCreateSystemDefaultDevice(),
        let queue = device.makeCommandQueue(),
        let commandBuffer = queue.makeCommandBuffer() else { return nil }

  scene.size = size
  // Gallery scenes are authored with `.resizeFill`, which is defined by the
  // hosting view — without one, SKRenderer draws nothing at all. With
  // `scene.size` equal to the viewport, `.fill` is the identity mapping.
  scene.scaleMode = .fill
  let renderer = SKRenderer(device: device)
  renderer.scene = scene
  renderer.update(atTime: 0)

  let width = Int(size.width)
  let height = Int(size.height)
  let descriptor = MTLTextureDescriptor.texture2DDescriptor(
    pixelFormat: .rgba8Unorm,
    width: width,
    height: height,
    mipmapped: false)
  descriptor.usage = [.renderTarget, .shaderRead]
  descriptor.storageMode = .shared
  guard let target = device.makeTexture(descriptor: descriptor) else { return nil }

  // SKRenderer does not paint the scene's background itself the way SKView
  // does — the pass's clear color has to be it.
  var red: CGFloat = 0, green: CGFloat = 0, blue: CGFloat = 0, alpha: CGFloat = 0
  scene.backgroundColor.getRed(&red, green: &green, blue: &blue, alpha: &alpha)

  let pass = MTLRenderPassDescriptor()
  pass.colorAttachments[0].texture = target
  pass.colorAttachments[0].loadAction = .clear
  pass.colorAttachments[0].storeAction = .store
  pass.colorAttachments[0].clearColor = MTLClearColor(
    red: Double(red), green: Double(green), blue: Double(blue), alpha: Double(alpha))

  renderer.render(
    withViewport: CGRect(origin: .zero, size: size),
    commandBuffer: commandBuffer,
    renderPassDescriptor: pass)
  commandBuffer.commit()
  commandBuffer.waitUntilCompleted()

  var bytes = [UInt8](repeating: 0, count: width * height * 4)
  bytes.withUnsafeMutableBytes { buffer in
    target.getBytes(
      buffer.baseAddress!,
      bytesPerRow: width * 4,
      from: MTLRegionMake2D(0, 0, width, height),
      mipmapLevel: 0)
  }

  guard let provider = CGDataProvider(data: Data(bytes) as CFData) else { return nil }
  return CGImage(
    width: width,
    height: height,
    bitsPerComponent: 8,
    bitsPerPixel: 32,
    bytesPerRow: width * 4,
    space: CGColorSpaceCreateDeviceRGB(),
    bitmapInfo: CGBitmapInfo(rawValue: CGImageAlphaInfo.premultipliedLast.rawValue),
    provider: provider,
    decode: nil,
    shouldInterpolate: false,
    intent: .defaultIntent)
}

/// Mean absolute per-channel difference between two renders, `0...255`.
///
/// `nil` when the sizes disagree — a size mismatch is a different failure from
/// a pixel mismatch, and reporting it as a large difference would hide which
/// one happened.
func meanChannelDifference(_ a: CGImage, _ b: CGImage) -> Double? {
  guard a.width == b.width, a.height == b.height,
        let left = rgbaBytes(of: a), let right = rgbaBytes(of: b) else { return nil }
  var total = 0.0
  for index in 0..<left.count {
    total += abs(Double(left[index]) - Double(right[index]))
  }
  return total / Double(left.count)
}

// MARK: - PNG IO and decoding

private func write(image: CGImage, to url: URL) throws {
  try FileManager.default.createDirectory(
    at: url.deletingLastPathComponent(),
    withIntermediateDirectories: true)
  guard let destination = CGImageDestinationCreateWithURL(
    url as CFURL, UTType.png.identifier as CFString, 1, nil) else {
    throw CocoaError(.fileWriteUnknown)
  }
  CGImageDestinationAddImage(destination, image, nil)
  guard CGImageDestinationFinalize(destination) else {
    throw CocoaError(.fileWriteUnknown)
  }
}

private func readImage(from url: URL) -> CGImage? {
  guard let source = CGImageSourceCreateWithURL(url as CFURL, nil) else { return nil }
  return CGImageSourceCreateImageAtIndex(source, 0, nil)
}

/// Both the rendered image and the decoded reference pass through this one
/// context configuration, so the comparison always sees the same byte layout.
func rgbaBytes(of image: CGImage) -> [UInt8]? {
  let width = image.width
  let height = image.height
  var bytes = [UInt8](repeating: 0, count: width * height * 4)
  let drawn = bytes.withUnsafeMutableBytes { buffer -> Bool in
    guard let context = CGContext(
      data: buffer.baseAddress,
      width: width,
      height: height,
      bitsPerComponent: 8,
      bytesPerRow: width * 4,
      space: CGColorSpaceCreateDeviceRGB(),
      bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue) else { return false }
    context.interpolationQuality = .none
    context.draw(image, in: CGRect(x: 0, y: 0, width: width, height: height))
    return true
  }
  return drawn ? bytes : nil
}
