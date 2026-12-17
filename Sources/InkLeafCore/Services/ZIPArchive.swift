import Foundation
import Compression

public enum ZIPArchiveError: LocalizedError {
    case unreadableFile
    case invalidArchive(String)
    case unsupportedCompressionMethod(UInt16)
    case decompressionFailed(String)
    case unsafeEntryPath(String)

    public var errorDescription: String? {
        switch self {
        case .unreadableFile:
            return "Unable to read the EPUB archive file."
        case .invalidArchive(let reason):
            return "Invalid EPUB ZIP archive: \(reason)"
        case .unsupportedCompressionMethod(let method):
            return "Unsupported ZIP compression method: \(method)"
        case .decompressionFailed(let name):
            return "Failed to decompress entry: \(name)"
        case .unsafeEntryPath(let path):
            return "Blocked unsafe archive entry path: \(path)"
        }
    }
}

/// Lightweight, zero-dependency native Swift ZIP archive extractor backed by Apple's Compression framework.
public struct ZIPArchive {
    private static let eocdSignature: UInt32 = 0x06054b50
    private static let centralHeaderSignature: UInt32 = 0x02014b50
    private static let localHeaderSignature: UInt32 = 0x04034b50
    private static let zip64LocatorSignature: UInt32 = 0x07064b50
    private static let zip64EOCDSignature: UInt32 = 0x06064b50

    private struct CentralEntry {
        let name: String
        let compressionMethod: UInt16
        let compressedSize: UInt64
        let uncompressedSize: UInt64
        let localHeaderOffset: UInt64
    }

    /// Extracts all files from a ZIP/EPUB archive at `sourceURL` into `destinationURL`.
    public static func extract(from sourceURL: URL, to destinationURL: URL) throws {
        guard let data = try? Data(contentsOf: sourceURL, options: .mappedIfSafe) else {
            throw ZIPArchiveError.unreadableFile
        }

        let entries = try parseCentralDirectory(in: data)
        let fileManager = FileManager.default
        try fileManager.createDirectory(at: destinationURL, withIntermediateDirectories: true)
        let canonicalDestPath = destinationURL.standardizedFileURL.path

        for entry in entries {
            let normalizedName = entry.name.replacingOccurrences(of: "\\", with: "/")
            if normalizedName.isEmpty || normalizedName.hasPrefix("/") {
                continue
            }

            let targetURL = destinationURL.appendingPathComponent(normalizedName).standardizedFileURL
            // Guard against Zip Slip directory traversal
            guard targetURL.path == canonicalDestPath || targetURL.path.hasPrefix(canonicalDestPath + "/") else {
                throw ZIPArchiveError.unsafeEntryPath(entry.name)
            }

            if normalizedName.hasSuffix("/") {
                try fileManager.createDirectory(at: targetURL, withIntermediateDirectories: true)
                continue
            }

            let parentDir = targetURL.deletingLastPathComponent()
            try fileManager.createDirectory(at: parentDir, withIntermediateDirectories: true)

            let payload = try extractPayload(for: entry, in: data)
            try payload.write(to: targetURL, options: [.atomic])
        }
    }

    // MARK: - Central Directory Parsing

    private static func parseCentralDirectory(in data: Data) throws -> [CentralEntry] {
        guard data.count >= 22 else {
            throw ZIPArchiveError.invalidArchive("File too small to be a ZIP archive.")
        }

        let maxSearchLength = min(data.count, 65_557)
        let searchStart = data.count - maxSearchLength
        var eocdOffset: Int?

        var cursor = data.count - 22
        while cursor >= searchStart {
            if readUInt32(data, at: cursor) == eocdSignature {
                let commentLength = Int(readUInt16(data, at: cursor + 20))
                if cursor + 22 + commentLength == data.count {
                    eocdOffset = cursor
                    break
                }
            }
            cursor -= 1
        }

        guard let eocd = eocdOffset else {
            throw ZIPArchiveError.invalidArchive("Missing End of Central Directory record.")
        }

        var totalEntries = UInt64(readUInt16(data, at: eocd + 10))
        var centralDirOffset = UInt64(readUInt32(data, at: eocd + 16))

        // Handle ZIP64 EOCD if present
        if eocd >= 20, readUInt32(data, at: eocd - 20) == zip64LocatorSignature {
            let zip64EOCDOffset = Int(readUInt64(data, at: eocd - 12))
            if zip64EOCDOffset >= 0,
               zip64EOCDOffset + 56 <= data.count,
               readUInt32(data, at: zip64EOCDOffset) == zip64EOCDSignature {
                totalEntries = readUInt64(data, at: zip64EOCDOffset + 32)
                centralDirOffset = readUInt64(data, at: zip64EOCDOffset + 48)
            }
        }

        var entries: [CentralEntry] = []
        entries.reserveCapacity(Int(min(totalEntries, 10_000)))

        var pos = Int(centralDirOffset)
        for _ in 0..<totalEntries {
            guard pos + 46 <= data.count else {
                throw ZIPArchiveError.invalidArchive("Truncated central directory.")
            }
            guard readUInt32(data, at: pos) == centralHeaderSignature else {
                throw ZIPArchiveError.invalidArchive("Invalid central directory header signature.")
            }

            let method = readUInt16(data, at: pos + 10)
            var compressedSize = UInt64(readUInt32(data, at: pos + 20))
            var uncompressedSize = UInt64(readUInt32(data, at: pos + 24))
            let nameLen = Int(readUInt16(data, at: pos + 28))
            let extraLen = Int(readUInt16(data, at: pos + 30))
            let commentLen = Int(readUInt16(data, at: pos + 32))
            var localHeaderOffset = UInt64(readUInt32(data, at: pos + 42))

            let nameStart = pos + 46
            let extraStart = nameStart + nameLen
            let nextPos = extraStart + extraLen + commentLen
            guard nextPos <= data.count else {
                throw ZIPArchiveError.invalidArchive("Central directory entry exceeds archive bounds.")
            }

            let nameData = data.subdata(in: nameStart..<extraStart)
            let name = String(data: nameData, encoding: .utf8)
                ?? String(data: nameData, encoding: .isoLatin1)
                ?? ""

            // Parse ZIP64 extra field if needed
            if extraLen > 0 && (compressedSize == 0xFFFF_FFFF || uncompressedSize == 0xFFFF_FFFF || localHeaderOffset == 0xFFFF_FFFF) {
                parseZIP64Extra(
                    data: data,
                    start: extraStart,
                    length: extraLen,
                    uncompressedSize: &uncompressedSize,
                    compressedSize: &compressedSize,
                    localHeaderOffset: &localHeaderOffset
                )
            }

            entries.append(
                CentralEntry(
                    name: name,
                    compressionMethod: method,
                    compressedSize: compressedSize,
                    uncompressedSize: uncompressedSize,
                    localHeaderOffset: localHeaderOffset
                )
            )
            pos = nextPos
        }

        return entries
    }

    private static func parseZIP64Extra(
        data: Data,
        start: Int,
        length: Int,
        uncompressedSize: inout UInt64,
        compressedSize: inout UInt64,
        localHeaderOffset: inout UInt64
    ) {
        var idx = start
        let end = start + length
        while idx + 4 <= end {
            let headerID = readUInt16(data, at: idx)
            let fieldSize = Int(readUInt16(data, at: idx + 2))
            idx += 4
            if headerID == 0x0001 {
                var fieldPos = idx
                let fieldEnd = min(idx + fieldSize, end)
                if uncompressedSize == 0xFFFF_FFFF, fieldPos + 8 <= fieldEnd {
                    uncompressedSize = readUInt64(data, at: fieldPos)
                    fieldPos += 8
                }
                if compressedSize == 0xFFFF_FFFF, fieldPos + 8 <= fieldEnd {
                    compressedSize = readUInt64(data, at: fieldPos)
                    fieldPos += 8
                }
                if localHeaderOffset == 0xFFFF_FFFF, fieldPos + 8 <= fieldEnd {
                    localHeaderOffset = readUInt64(data, at: fieldPos)
                }
                return
            }
            idx += fieldSize
        }
    }

    // MARK: - Payload Extraction & Deflate

    private static func extractPayload(for entry: CentralEntry, in data: Data) throws -> Data {
        let localOffset = Int(entry.localHeaderOffset)
        guard localOffset + 30 <= data.count,
              readUInt32(data, at: localOffset) == localHeaderSignature else {
            throw ZIPArchiveError.invalidArchive("Invalid local file header for \(entry.name)")
        }

        let localNameLen = Int(readUInt16(data, at: localOffset + 26))
        let localExtraLen = Int(readUInt16(data, at: localOffset + 28))
        let payloadStart = localOffset + 30 + localNameLen + localExtraLen
        let payloadEnd = payloadStart + Int(entry.compressedSize)

        guard payloadStart >= 0, payloadEnd <= data.count, payloadEnd >= payloadStart else {
            throw ZIPArchiveError.invalidArchive("Truncated entry payload for \(entry.name)")
        }

        if entry.compressedSize == 0 {
            return Data()
        }

        let compressedSlice = data.subdata(in: payloadStart..<payloadEnd)

        switch entry.compressionMethod {
        case 0: // Stored (uncompressed)
            return compressedSlice
        case 8: // Deflated (raw RFC 1951 deflate stream)
            return try inflateRawDeflate(compressedSlice, expectedSize: Int(entry.uncompressedSize), entryName: entry.name)
        default:
            throw ZIPArchiveError.unsupportedCompressionMethod(entry.compressionMethod)
        }
    }

    private static func inflateRawDeflate(_ compressed: Data, expectedSize: Int, entryName: String) throws -> Data {
        var stream = compression_stream(
            dst_ptr: UnsafeMutablePointer<UInt8>.allocate(capacity: 1),
            dst_size: 0,
            src_ptr: UnsafePointer<UInt8>(bitPattern: 1)!,
            src_size: 0,
            state: nil
        )
        let dummyDst = stream.dst_ptr
        defer { dummyDst.deallocate() }

        let initStatus = compression_stream_init(&stream, COMPRESSION_STREAM_DECODE, COMPRESSION_ZLIB)
        guard initStatus != COMPRESSION_STATUS_ERROR else {
            throw ZIPArchiveError.decompressionFailed(entryName)
        }
        defer { compression_stream_destroy(&stream) }

        let chunkSize = 65_536
        let dstBuffer = UnsafeMutablePointer<UInt8>.allocate(capacity: chunkSize)
        defer { dstBuffer.deallocate() }

        var output = Data()
        if expectedSize > 0 && expectedSize < 64 * 1024 * 1024 {
            output.reserveCapacity(expectedSize)
        }

        try compressed.withUnsafeBytes { rawBuffer in
            guard let baseAddress = rawBuffer.bindMemory(to: UInt8.self).baseAddress else {
                return
            }
            stream.src_ptr = baseAddress
            stream.src_size = compressed.count

            while true {
                stream.dst_ptr = dstBuffer
                stream.dst_size = chunkSize

                let flags = Int32(COMPRESSION_STREAM_FINALIZE.rawValue)
                let status = compression_stream_process(&stream, flags)
                let produced = chunkSize - stream.dst_size
                if produced > 0 {
                    output.append(dstBuffer, count: produced)
                }

                switch status {
                case COMPRESSION_STATUS_OK:
                    if produced == 0 && stream.src_size == 0 {
                        throw ZIPArchiveError.decompressionFailed(entryName)
                    }
                case COMPRESSION_STATUS_END:
                    return
                default:
                    throw ZIPArchiveError.decompressionFailed(entryName)
                }
            }
        }

        return output
    }

    // MARK: - Little-Endian Readers

    private static func readUInt16(_ data: Data, at offset: Int) -> UInt16 {
        UInt16(data[offset]) | (UInt16(data[offset + 1]) << 8)
    }

    private static func readUInt32(_ data: Data, at offset: Int) -> UInt32 {
        UInt32(data[offset])
            | (UInt32(data[offset + 1]) << 8)
            | (UInt32(data[offset + 2]) << 16)
            | (UInt32(data[offset + 3]) << 24)
    }

    private static func readUInt64(_ data: Data, at offset: Int) -> UInt64 {
        let low = UInt64(readUInt32(data, at: offset))
        let high = UInt64(readUInt32(data, at: offset + 4))
        return low | (high << 32)
    }
}
