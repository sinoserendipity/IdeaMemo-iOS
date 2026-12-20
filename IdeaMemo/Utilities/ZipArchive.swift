import Foundation
import Compression

/// Minimal ZIP reader / writer (stored + deflate, no encryption, no zip64).
/// Kept dependency-free so the project still builds without SPM packages.
enum ZipError: Error, LocalizedError {
    case invalidArchive
    case unsupported(String)

    var errorDescription: String? {
        switch self {
        case .invalidArchive: return "不是有效的 ZIP 文件"
        case .unsupported(let message): return message
        }
    }
}

struct ZipArchive {
    // MARK: - Writer

    struct Writer {
        private struct CentralEntry {
            let nameData: Data
            let crc: UInt32
            let compSize: UInt32
            let uncompSize: UInt32
            let method: UInt16
            let flags: UInt16
            let dosTime: UInt16
            let dosDate: UInt16
            let offset: UInt32
        }

        private var data = Data()
        private var entries: [CentralEntry] = []

        /// Adds a file entry. `compress` uses raw deflate when it actually shrinks the payload.
        mutating func add(path: String, data entryData: Data, compress: Bool = true) {
            let nameData = Data(path.utf8)
            let crc = CRC32.checksum(entryData)
            var method: UInt16 = 0
            var payload = entryData
            if compress, !entryData.isEmpty,
               let deflated = ZipArchive.deflate(entryData), deflated.count < entryData.count {
                method = 8
                payload = deflated
            }
            let offset = UInt32(data.count)
            let (dosTime, dosDate) = ZipArchive.dosDateTime(Date())
            let flags: UInt16 = 0x0800 // UTF-8 file names

            data.appendLE(UInt32(0x04034b50))
            data.appendLE(UInt16(20))
            data.appendLE(flags)
            data.appendLE(method)
            data.appendLE(dosTime)
            data.appendLE(dosDate)
            data.appendLE(crc)
            data.appendLE(UInt32(payload.count))
            data.appendLE(UInt32(entryData.count))
            data.appendLE(UInt16(nameData.count))
            data.appendLE(UInt16(0))
            data.append(nameData)
            data.append(payload)

            entries.append(CentralEntry(
                nameData: nameData,
                crc: crc,
                compSize: UInt32(payload.count),
                uncompSize: UInt32(entryData.count),
                method: method,
                flags: flags,
                dosTime: dosTime,
                dosDate: dosDate,
                offset: offset
            ))
        }

        mutating func finalize() -> Data {
            let centralStart = UInt32(data.count)
            for entry in entries {
                data.appendLE(UInt32(0x02014b50))
                data.appendLE(UInt16(20)) // version made by
                data.appendLE(UInt16(20)) // version needed
                data.appendLE(entry.flags)
                data.appendLE(entry.method)
                data.appendLE(entry.dosTime)
                data.appendLE(entry.dosDate)
                data.appendLE(entry.crc)
                data.appendLE(entry.compSize)
                data.appendLE(entry.uncompSize)
                data.appendLE(UInt16(entry.nameData.count))
                data.appendLE(UInt16(0)) // extra length
                data.appendLE(UInt16(0)) // comment length
                data.appendLE(UInt16(0)) // disk number start
                data.appendLE(UInt16(0)) // internal attributes
                data.appendLE(UInt32(0)) // external attributes
                data.appendLE(entry.offset)
                data.append(entry.nameData)
            }
            let centralSize = UInt32(data.count) - centralStart
            let count = UInt16(entries.count)
            data.appendLE(UInt32(0x06054b50))
            data.appendLE(UInt16(0))
            data.appendLE(UInt16(0))
            data.appendLE(count)
            data.appendLE(count)
            data.appendLE(centralSize)
            data.appendLE(centralStart)
            data.appendLE(UInt16(0))
            return data
        }
    }

    // MARK: - Reader

    /// Extracts every file entry into memory. Paths are kept as written in the archive.
    static func extract(_ data: Data) throws -> [String: Data] {
        guard data.count >= 22 else { throw ZipError.invalidArchive }
        let bytes = [UInt8](data)

        // Locate End Of Central Directory record (may be preceded by a comment up to 64 KB).
        var eocd: Int?
        let lowest = max(0, bytes.count - 22 - 65535)
        var scan = bytes.count - 22
        while scan >= lowest {
            if bytes[scan] == 0x50, bytes[scan + 1] == 0x4b, bytes[scan + 2] == 0x05, bytes[scan + 3] == 0x06 {
                eocd = scan
                break
            }
            scan -= 1
        }
        guard let eocd else { throw ZipError.invalidArchive }

        let total = Int(readU16(bytes, eocd + 10))
        let centralOffset = Int(readU32(bytes, eocd + 16))
        guard centralOffset >= 0, centralOffset <= bytes.count else { throw ZipError.invalidArchive }

        var result: [String: Data] = [:]
        var cursor = centralOffset
        for _ in 0..<total {
            guard cursor + 46 <= bytes.count, readU32(bytes, cursor) == 0x02014b50 else {
                throw ZipError.invalidArchive
            }
            let flags = readU16(bytes, cursor + 8)
            let method = readU16(bytes, cursor + 10)
            let compSize = Int(readU32(bytes, cursor + 20))
            let uncompSize = Int(readU32(bytes, cursor + 24))
            let nameLen = Int(readU16(bytes, cursor + 28))
            let extraLen = Int(readU16(bytes, cursor + 30))
            let commentLen = Int(readU16(bytes, cursor + 32))
            let localOffset = Int(readU32(bytes, cursor + 42))
            let nameStart = cursor + 46
            guard nameStart + nameLen <= bytes.count else { throw ZipError.invalidArchive }
            let nameData = Data(bytes[nameStart..<(nameStart + nameLen)])
            let name = String(data: nameData, encoding: .utf8)
                ?? String(data: nameData, encoding: .isoLatin1)
                ?? ""
            cursor = nameStart + nameLen + extraLen + commentLen

            if name.hasSuffix("/") { continue }
            if flags & 0x0001 != 0 { throw ZipError.unsupported(Lf("不支持加密的 ZIP：%@", name)) }
            guard localOffset + 30 <= bytes.count, readU32(bytes, localOffset) == 0x04034b50 else {
                throw ZipError.invalidArchive
            }
            let localNameLen = Int(readU16(bytes, localOffset + 26))
            let localExtraLen = Int(readU16(bytes, localOffset + 28))
            let dataStart = localOffset + 30 + localNameLen + localExtraLen
            guard dataStart + compSize <= bytes.count else { throw ZipError.invalidArchive }
            let raw = Data(bytes[dataStart..<(dataStart + compSize)])

            let content: Data
            switch method {
            case 0:
                content = raw
            case 8:
                guard let inflated = inflate(raw, expectedSize: uncompSize) else {
                    throw ZipError.unsupported(Lf("无法解压文件：%@", name))
                }
                content = inflated
            default:
                throw ZipError.unsupported(Lf("不支持的压缩方式（%lld）：%@", Int(method), name))
            }
            result[name] = content
        }
        return result
    }

    // MARK: - Deflate / inflate

    private static func deflate(_ input: Data) -> Data? {
        guard !input.isEmpty else { return nil }
        let capacity = input.count + 1024 + input.count / 8
        var output = Data(count: capacity)
        let written = output.withUnsafeMutableBytes { dst -> Int in
            input.withUnsafeBytes { src -> Int in
                guard let dstPtr = dst.bindMemory(to: UInt8.self).baseAddress,
                      let srcPtr = src.bindMemory(to: UInt8.self).baseAddress else { return 0 }
                return compression_encode_buffer(dstPtr, capacity, srcPtr, input.count, nil, COMPRESSION_ZLIB)
            }
        }
        guard written > 0, written <= capacity else { return nil }
        return Data(output.prefix(written))
    }

    private static func inflate(_ input: Data, expectedSize: Int) -> Data? {
        if expectedSize == 0 { return Data() }
        var output = Data(count: expectedSize)
        let written = output.withUnsafeMutableBytes { dst -> Int in
            input.withUnsafeBytes { src -> Int in
                guard let dstPtr = dst.bindMemory(to: UInt8.self).baseAddress,
                      let srcPtr = src.bindMemory(to: UInt8.self).baseAddress else { return 0 }
                return compression_decode_buffer(dstPtr, expectedSize, srcPtr, input.count, nil, COMPRESSION_ZLIB)
            }
        }
        guard written == expectedSize else { return nil }
        return output
    }

    // MARK: - Helpers

    private static func readU16(_ bytes: [UInt8], _ offset: Int) -> UInt16 {
        UInt16(bytes[offset]) | (UInt16(bytes[offset + 1]) << 8)
    }

    private static func readU32(_ bytes: [UInt8], _ offset: Int) -> UInt32 {
        UInt32(bytes[offset])
            | (UInt32(bytes[offset + 1]) << 8)
            | (UInt32(bytes[offset + 2]) << 16)
            | (UInt32(bytes[offset + 3]) << 24)
    }

    private static func dosDateTime(_ date: Date) -> (UInt16, UInt16) {
        let components = Calendar(identifier: .gregorian).dateComponents(
            [.year, .month, .day, .hour, .minute, .second],
            from: date
        )
        let year = max(1980, components.year ?? 1980)
        let hour = UInt16(clamping: components.hour ?? 0)
        let minute = UInt16(clamping: components.minute ?? 0)
        let second = UInt16(clamping: components.second ?? 0)
        let dosTime: UInt16 = (hour << 11) | (minute << 5) | (second / 2)
        let yearValue = UInt16(clamping: year - 1980)
        let monthValue = UInt16(clamping: components.month ?? 1)
        let dayValue = UInt16(clamping: components.day ?? 1)
        let dosDate: UInt16 = (yearValue << 9) | (monthValue << 5) | dayValue
        return (dosTime, dosDate)
    }
}

/// CRC-32 (IEEE 802.3 polynomial), required by the ZIP format.
private enum CRC32 {
    private static let table: [UInt32] = (0..<256).map { value -> UInt32 in
        var crc = UInt32(value)
        for _ in 0..<8 {
            crc = (crc & 1) != 0 ? (0xEDB88320 ^ (crc >> 1)) : (crc >> 1)
        }
        return crc
    }

    static func checksum(_ data: Data) -> UInt32 {
        var crc: UInt32 = 0xFFFFFFFF
        for byte in data {
            crc = table[Int((crc ^ UInt32(byte)) & 0xFF)] ^ (crc >> 8)
        }
        return crc ^ 0xFFFFFFFF
    }
}

private extension Data {
    mutating func appendLE(_ value: UInt16) {
        append(UInt8(value & 0xFF))
        append(UInt8((value >> 8) & 0xFF))
    }

    mutating func appendLE(_ value: UInt32) {
        append(UInt8(value & 0xFF))
        append(UInt8((value >> 8) & 0xFF))
        append(UInt8((value >> 16) & 0xFF))
        append(UInt8((value >> 24) & 0xFF))
    }
}
