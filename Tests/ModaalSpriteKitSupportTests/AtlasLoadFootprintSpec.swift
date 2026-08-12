// Copyright (c) 2026 Modaal.dev
// Licensed under the MIT License. See LICENSE file for details.

@testable import ModaalSpriteKitSupport
import Darwin
import Foundation
import Nimble
import Quick
import SpriteKit

/// What loading a page costs, in memory, while it is happening.
///
/// This is the property most likely to be regressed by a well-meaning change
/// and least likely to be noticed: routing the page through `CIImage` and
/// `CGImage` to get an `SKTexture` produces a **byte-identical** image, so
/// nothing looks wrong — it just holds the compressed source, a decoder's
/// scratch buffer and the output all at once. Measured on device that path
/// peaked at **5.16×** the decoded page against **1.01×** for handing the bytes
/// straight to `SKTexture(data:size:)`.
///
/// So the assertion is on the *ratio* of peak growth to the page's own decoded
/// size, and the fixture used here is deliberately large: a 64×64 test page is
/// 16 KB, which is far below the noise floor of any footprint measurement, and
/// an assertion that cannot fail is worse than none.
final class AtlasLoadFootprintSpec: QuickSpec {
  static override func spec() {

    context("loading a page") {
      it("costs about what the page costs, and not a duplicate of it") {
        let side = 1024
        let decodedBytes = side * side * 4  // 4 MiB

        let root = try makeLargeAtlas(side: side)
        defer { try? FileManager.default.removeItem(at: root) }
        let descriptor = try AtlasFixture.bundleDescriptor(at: root, name: "Big")

        // Settle first: the first touch of these frameworks allocates, and
        // that cost would otherwise be charged to the page.
        _ = try? TextureAtlasLoader().loadAtlas(AtlasFixture.descriptor())

        let before = physFootprint()
        let atlas = try TextureAtlasLoader().loadAtlas(descriptor)
        // Force the upload rather than measuring a lazy handle.
        var uploaded = false
        SKTexture.preload(atlas.pageTextures) { uploaded = true }
        expect(waitForCondition { uploaded }) == true
        let after = physFootprint()

        let growth = Double(after) - Double(before)
        let ratio = growth / Double(decodedBytes)

        // 1.1× is the bar the measured `SKTexture(data:size:)` path clears at
        // 1.01×. The failure this catches is a *multiple*, not a few percent,
        // so a generous bar still catches it while leaving room for the
        // allocator's own noise.
        expect(ratio).to(
          beLessThanOrEqualTo(1.1),
          description: """
            loading a \(decodedBytes / 1024) KiB page grew the footprint by \
            \(Int(growth) / 1024) KiB (\(String(format: "%.2f", ratio))×). \
            Something is holding a second copy of the page — the usual cause is \
            a CIImage/CGImage round-trip on the way to SKTexture.
            """)

        // …and the lower bound, which is what stops this from being an
        // assertion that cannot fail. If the page were never actually made
        // resident — a lazy handle, a load that silently did nothing — the
        // growth would be near zero and the ratio would pass the bar above
        // while measuring nothing at all.
        expect(ratio).to(
          beGreaterThanOrEqualTo(0.9),
          description: """
            the page does not appear to have been made resident at all \
            (grew \(Int(growth) / 1024) KiB for a \(decodedBytes / 1024) KiB \
            page), so the ceiling above proves nothing.
            """)
        expect(atlas.pageTextures).to(haveCount(1))
        expect(atlas.textureNames).to(contain("big"))
      }
    } // context("loading a page")
  }
}

// MARK: - Support

/// The task's physical footprint — the number the OS terminates apps on, and
/// not the same as resident size.
private func physFootprint() -> UInt64 {
  var info = task_vm_info_data_t()
  var count = mach_msg_type_number_t(
    MemoryLayout<task_vm_info_data_t>.size / MemoryLayout<natural_t>.size)
  let result = withUnsafeMutablePointer(to: &info) {
    $0.withMemoryRebound(to: integer_t.self, capacity: Int(count)) {
      task_info(mach_task_self_, task_flavor_t(TASK_VM_INFO), $0, &count)
    }
  }
  return result == KERN_SUCCESS ? info.phys_footprint : 0
}

/// A real page, big enough to measure: one sprite filling a `side`×`side` page.
private func makeLargeAtlas(side: Int) throws -> URL {
  let root = URL(fileURLWithPath: NSTemporaryDirectory())
    .appendingPathComponent("atlas-big-\(UUID().uuidString)")
  let atlases = root.appendingPathComponent("Atlases")
  try FileManager.default.createDirectory(at: atlases, withIntermediateDirectories: true)

  var page = Data(pvrHeader(width: side, height: side))
  page.append(Data(count: side * side * 4))
  try page.write(to: atlases.appendingPathComponent("Big.1.pvr"))

  let map: [String: Any] = [
    "frames": [
      "big": [
        "frame": ["x": 0, "y": 0, "w": side, "h": side],
        "rotated": false,
        "trimmed": false,
        "spriteSourceSize": ["x": 0, "y": 0, "w": side, "h": side],
        "sourceSize": ["w": side, "h": side],
      ]
    ],
    "meta": [
      "image": "Big.1.pvr",
      "size": ["w": side, "h": side],
      "modaal": ["premultiplied": true, "colorSpace": "sRGB"],
    ],
  ]
  try JSONSerialization.data(withJSONObject: map)
    .write(to: atlases.appendingPathComponent("Big.1.json"))
  return root
}

/// A PVR v3 header for an uncompressed RGBA8888 page, premultiplied and sRGB.
private func pvrHeader(width: Int, height: Int) -> [UInt8] {
  var out: [UInt8] = []
  func append(_ value: UInt32) {
    withUnsafeBytes(of: value.littleEndian) { out.append(contentsOf: $0) }
  }
  append(PVRHeader.magic)
  append(PVRHeader.premultipliedFlag)
  append(PVRHeader.rgba8888Lo)
  append(PVRHeader.rgba8888Hi)
  append(PVRHeader.colourSpaceSRGB)
  append(0)  // channel type
  append(UInt32(height))  // height precedes width
  append(UInt32(width))
  append(1)  // depth
  append(1)  // surfaces
  append(1)  // faces
  append(1)  // mip levels
  append(0)  // no metadata
  return out
}
