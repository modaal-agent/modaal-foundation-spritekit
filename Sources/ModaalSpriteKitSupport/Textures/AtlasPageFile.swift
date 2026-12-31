// Copyright (c) 2026 Modaal.dev
// Licensed under the MIT License. See LICENSE file for details.

import AppleTextureEncoder
import Compression
import Foundation

/// The file of a page: a PVR v3 container, plain (`.pvr`) or packed with LZFSE
/// (`.pvr.lzfse`).
///
/// A packed page is one LZFSE stream. Its first block is an uncompressed one,
/// `bvx-` and a length of four bytes, that holds the container's header and
/// nothing else; the blocks after it hold the pixels. So the header is read and
/// checked before anything is unpacked.
struct AtlasPageFile {

  let header: PVRHeader.Fields

  private let file: String
  private let isPacked: Bool
  /// What follows the header: the pixels, or an LZFSE stream of them.
  private let body: Data

  init(_ data: Data, file: String) throws {
    self.file = file
    // The names of all LZFSE blocks start with these characters.
    isPacked = data.starts(with: Data("bvx".utf8))
    // The name of the first block and its length.
    let start = isPacked ? 8 : 0
    let noHeaderBlock = TextureAtlasError.unsupportedPage(
      file: file,
      reason: "its LZFSE stream does not start with a block that holds the header alone")

    if isPacked, !data.starts(with: Data("bvx-".utf8)) { throw noHeaderBlock }
    header = try PVRHeader.read(data.dropFirst(start), file: file)
    if isPacked {
      let length = data.dropFirst(4).prefix(4).reversed().reduce(0) { $0 << 8 | Int($1) }
      guard length == header.pixelDataOffset else { throw noHeaderBlock }
    }
    body = data.dropFirst(start + header.pixelDataOffset)
  }

  /// The pixels as SpriteKit takes them: RGBA, 8 bits each, the top row first.
  func pixels() throws -> Data {
    let count = header.pixelDataLength
    let stored = isPacked ? unpacked(count) : body.prefix(count)
    guard stored.count == count else {
      throw TextureAtlasError.unsupportedPage(
        file: file,
        reason: """
          it holds fewer pixels than the \(header.size.w)×\(header.size.h) image \
          its header declares
          """)
    }
    switch header.format {
    case .rgba8888: return stored
    case .astc4x4: return try decoded(stored)
    }
  }

  /// The first `count` bytes of the LZFSE stream, or fewer when it ends before.
  private func unpacked(_ count: Int) -> Data {
    var bytes = Data(count: count)
    let unpacked = bytes.withUnsafeMutableBytes { bytes in
      body.withUnsafeBytes { stream -> Int in
        guard let bytes = bytes.bindMemory(to: UInt8.self).baseAddress,
          let start = stream.bindMemory(to: UInt8.self).baseAddress
        else { return 0 }
        return compression_decode_buffer(bytes, count, start, stream.count, nil, COMPRESSION_LZFSE)
      }
    }
    return bytes.prefix(unpacked)
  }

  /// The pixels of ASTC blocks, from the system's texture library.
  private func decoded(_ stored: Data) throws -> Data {
    let size = header.size
    // The library takes blocks at a multiple of 16 bytes. That is where memory of
    // their own starts, and not where the header of a plain page ends.
    let blocks =
      isPacked
      ? stored : stored.withUnsafeBytes { Data(bytes: $0.baseAddress!, count: $0.count) }
    var pixels = Data(count: size.w * size.h * 4)
    let isDecoded = pixels.withUnsafeMutableBytes { pixels in
      blocks.withUnsafeBytes { blocks -> Bool in
        guard
          let decoder = at_encoder_create(
            at_texel_format_rgba8_unorm, at_alpha_premultiplied, at_block_format_astc_4x4_ldr,
            at_alpha_premultiplied, nil),
          let blocksStart = UnsafeMutableRawPointer(mutating: blocks.baseAddress),
          let pixelsStart = pixels.baseAddress
        else { return false }
        var from = at_block_buffer_t(
          blocks: blocksStart, rowBytes: (size.w + 3) / 4 * 16, sliceBytes: blocks.count)
        var to = at_texel_region_t(
          texels: pixelsStart, validSize: at_size_t(x: UInt32(size.w), y: UInt32(size.h), z: 1),
          rowBytes: size.w * 4, sliceBytes: pixels.count)
        return at_encoder_decompress_texels(decoder, &from, &to, at_flags_default)
          == at_error_success
      }
    }
    guard isDecoded else {
      throw TextureAtlasError.unsupportedPage(
        file: file, reason: "its ASTC blocks cannot be read")
    }
    return pixels
  }
}
