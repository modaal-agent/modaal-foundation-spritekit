// Copyright (c) 2026 Modaal.dev
// Licensed under the MIT License. See LICENSE file for details.

@testable import ModaalSpriteKitSupport
import Foundation
import Nimble
import Quick

/// Page files on their own, without SpriteKit: what is read, and what is refused.
final class AtlasPageFileSpec: QuickSpec {
  static override func spec() {

    // No side of the page is a multiple of four.
    let size = AtlasSize(w: 90, h: 61)
    let pixels = softRamps(size)

    func errorFrom(_ file: Data) -> TextureAtlasError? {
      do {
        _ = try AtlasPageFile(file, file: "Page.1.pvr.lzfse").pixels()
        return nil
      } catch {
        return error as? TextureAtlasError
      }
    }

    /// Every refusal here names the file, and is the error of a page that is not
    /// what the loader reads.
    func expectRefused(_ file: Data, _ reason: String? = nil, line: UInt = #line) {
      let error = errorFrom(file)
      guard case let .unsupportedPage(name, given) = error else {
        fail("expected an unsupported-page error, got \(String(describing: error))", line: line)
        return
      }
      expect(line: line, name) == "Page.1.pvr.lzfse"
      if let reason { expect(line: line, given).to(contain(reason)) }
    }

    context("a page in a form it reads") {
      it("gives the pixels of a packed page as they were") {
        for form in [PageForm.plain, .lzfse] {
          let page = try AtlasPageFile(form.file(pixels, size: size), file: "Page.1")
          expect(page.header.size) == size
          expect(page.header.format) == .rgba8888
          expect(try page.pixels() == pixels).to(beTrue(), description: "\(form)")
        }
      }

      it("gives pixels close to those the blocks were made of") {
        for form in [PageForm.astc, .plainASTC] {
          let page = try AtlasPageFile(form.file(pixels, size: size), file: "Page.1")
          expect(page.header.format) == .astc4x4
          let read = try page.pixels()
          expect(read.count) == pixels.count
          let largest = zip(read, pixels).map { abs(Int($0) - Int($1)) }.max()
          expect(largest).to(beLessThan(8), description: "\(form)")
        }
      }
    } // context("a page in a form it reads")

    context("a file it cannot use") {
      it("refuses a stream that another tool made of the whole container") {
        // Unpacked, it is the same page. Its header is found only by unpacking.
        let container = pvrHeader(size) + pixels
        expectRefused(try packed(container), "the header alone")
        expectRefused(plainLZFSEBlock(container) + Data("bvx$".utf8), "the header alone")
      }

      it("refuses a page that ends too early, wherever it is cut") {
        for form in PageForm.allCases {
          let file = try form.file(pixels, size: size)
          for length in [0, 7, 40, 70, 80, file.count / 2, file.count - 20] {
            expectRefused(file.prefix(length))
          }
        }
      }

      it("refuses pixels in a format of which it knows nothing") {
        // Bytes 8 to 15 are the format; 3 is PVRTC with 4 bits per pixel.
        var file = pvrHeader(size) + pixels
        file.replaceSubrange(8..<16, with: [3, 0, 0, 0, 0, 0, 0, 0])
        expectRefused(file, "neither RGBA8888 nor ASTC")
      }

      it("refuses an image, which is what an artist's export is") {
        expectRefused(Data([0x89, 0x50, 0x4E, 0x47]) + Data(count: 100), "not a PVR v3 container")
      }
    } // context("a file it cannot use")
  }
}

/// Soft ramps, as blocks can keep them.
private func softRamps(_ size: AtlasSize) -> Data {
  var pixels = Data(capacity: size.w * size.h * 4)
  for y in 0..<size.h {
    for x in 0..<size.w {
      let pixel: [UInt8] = [UInt8(x * 2), UInt8(y * 3), UInt8(200 - x - y), 255]
      pixels.append(contentsOf: pixel)
    }
  }
  return pixels
}
