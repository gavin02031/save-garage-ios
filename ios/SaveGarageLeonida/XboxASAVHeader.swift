import Foundation

/// Native Swift reader for the Xbox/PS5 ASAV story-save envelope.
/// It deliberately validates the container before any editing or upload is attempted.
struct XboxASAVHeader {
    static let headerSize = 0x170
    static let integritySize = 32
    static let storyFlags: UInt32 = 0x180
    static let storyKind: UInt32 = 1
    static let storyMode: UInt32 = 3

    let version: UInt32
    let kind: UInt32
    let mode: UInt32
    let flags: UInt32
    let clearSize: UInt32
    let decodedSize: UInt32
    let savedAt: Date
    let title: String
    let slot: String
    let autosave: UInt32
    let listParameter: UInt32
    let completion: Float
    let index: UInt32
    let checksum: UInt32
    let logicalEnd: UInt32
    let checksumValid: Bool

    var platform: String {
        switch version {
        case 1: return "PlayStation"
        case 2: return "Xbox"
        default: return "Unknown"
        }
    }

    var isXboxStorySave: Bool {
        version == 2 && kind == Self.storyKind && mode == Self.storyMode &&
        flags == Self.storyFlags && slot.range(of: #"^SARC[0-9]{4}$"#, options: .regularExpression) != nil
    }

    static func parse(_ data: Data) throws -> XboxASAVHeader {
        guard data.count >= headerSize, data.prefix(4) == Data("ASAV".utf8) else {
            throw ASAVError.notASAV
        }

        let version = try u32(data, 0x004)
        let kind = try u32(data, 0x008)
        let mode = try u32(data, 0x00C)
        let flags = try u32(data, 0x010)
        let headerLength = try u32(data, 0x014)
        let clearSize = try u32(data, 0x018)
        let decodedSize = try u32(data, 0x01C)
        let timestamp = try u64(data, 0x020)
        let titleBytes = data.subdata(in: 0x028..<0x128)
        let title = String(decoding: titleBytes, as: UTF16LE.self).split(separator: "\0", maxSplits: 1).first.map(String.init) ?? ""
        let slotBytes = data.subdata(in: 0x128..<0x150)
        let slot = String(decoding: slotBytes.prefix { $0 != 0 }, as: UTF8.self)
        let autosave = try u32(data, 0x150)
        let listParameter = try u32(data, 0x154)
        let completion = try f32(data, 0x158)
        let index = try u32(data, 0x15C)
        let checksum = try u32(data, 0x160)
        let logicalEnd = try u32(data, 0x168)

        guard headerLength == UInt32(headerSize) else { throw ASAVError.invalidHeader("Unexpected header length.") }
        guard version == 1 || version == 2 else { throw ASAVError.invalidHeader("Unknown ASAV version.") }
        guard kind == storyKind, mode == storyMode, flags == storyFlags,
              slot.range(of: #"^SARC[0-9]{4}$"#, options: .regularExpression) != nil else {
            throw ASAVError.notStorySave
        }
        guard logicalEnd >= UInt32(headerSize + 16 + integritySize),
              (Int(logicalEnd) - headerSize - integritySize).isMultiple(of: 16),
              Int(logicalEnd) <= data.count else {
            throw ASAVError.invalidHeader("The save's declared length is inconsistent.")
        }
        guard clearSize >= UInt32(headerSize), decodedSize >= UInt32(headerSize),
              clearSize <= UInt32(64 * 1024 * 1024), decodedSize <= UInt32(64 * 1024 * 1024) else {
            throw ASAVError.invalidHeader("The save declares an unsupported content size.")
        }

        let computed = headerChecksum(data)
        guard computed == checksum else { throw ASAVError.badChecksum }

        return XboxASAVHeader(
            version: version, kind: kind, mode: mode, flags: flags,
            clearSize: clearSize, decodedSize: decodedSize,
            savedAt: Date(timeIntervalSince1970: TimeInterval(timestamp)),
            title: title, slot: slot, autosave: autosave,
            listParameter: listParameter, completion: completion,
            index: index, checksum: checksum, logicalEnd: logicalEnd,
            checksumValid: true
        )
    }

    private static func u32(_ data: Data, _ offset: Int) throws -> UInt32 {
        guard offset >= 0, offset + 4 <= data.count else { throw ASAVError.truncated }
        return data.withUnsafeBytes { $0.loadUnaligned(fromByteOffset: offset, as: UInt32.self).littleEndian }
    }

    private static func u64(_ data: Data, _ offset: Int) throws -> UInt64 {
        guard offset >= 0, offset + 8 <= data.count else { throw ASAVError.truncated }
        return data.withUnsafeBytes { $0.loadUnaligned(fromByteOffset: offset, as: UInt64.self).littleEndian }
    }

    private static func f32(_ data: Data, _ offset: Int) throws -> Float {
        Float(bitPattern: try u32(data, offset))
    }

    private static func headerChecksum(_ data: Data) -> UInt32 {
        var header = Array(data.prefix(headerSize))
        header.replaceSubrange(0x160..<0x164, with: [0, 0, 0, 0])
        var hash: UInt32 = 0x4BF672ED
        for byte in header {
            let signed = Int32(Int8(bitPattern: byte))
            hash = hash &+ UInt32(bitPattern: signed)
            hash = hash &+ (hash &<< 10)
            hash ^= hash >> 6
        }
        hash = hash &+ (hash &<< 3)
        hash ^= hash >> 11
        hash = hash &+ (hash &<< 15)
        return hash
    }
}

enum ASAVError: LocalizedError {
    case notASAV
    case truncated
    case notStorySave
    case badChecksum
    case invalidHeader(String)

    var errorDescription: String? {
        switch self {
        case .notASAV: return "This file does not contain an ASAV save."
        case .truncated: return "The save file is truncated."
        case .notStorySave: return "This ASAV file is not a supported story save slot."
        case .badChecksum: return "The ASAV header checksum is invalid. The file may be damaged."
        case .invalidHeader(let message): return message
        }
    }
}
