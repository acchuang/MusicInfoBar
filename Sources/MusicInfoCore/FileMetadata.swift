import Foundation

/// Metadata for a local audio file inspected via AVFoundation.
public struct FileMetadata: Equatable, Sendable {
    public var name: String = ""
    public var container: String = ""   // file extension uppercased, e.g. "FLAC"
    public var codec: String = ""       // friendly codec name, e.g. "AAC", "FLAC", "Apple Lossless"
    public var bitRate: String = ""     // kbps, e.g. "320"
    public var sampleRate: String = ""  // Hz, e.g. "44100"
    public var duration: String = ""    // seconds, e.g. "233.5"
    public init() {}
}

/// Converts a FourCC (UInt32, big-endian) to its 4-character string.
/// e.g. 0x61616320 -> "aac ", 0x666C6163 -> "flac".
public func fourCharCodeToString(_ code: UInt32) -> String {
    let bytes: [UInt8] = [
        UInt8((code >> 24) & 0xFF),
        UInt8((code >> 16) & 0xFF),
        UInt8((code >> 8) & 0xFF),
        UInt8(code & 0xFF),
    ]
    return String(bytes.map { Character(UnicodeScalar($0)) })
}

/// Maps an audio format description subtype (CoreAudio FourCC) to a friendly name.
/// Unknown subtypes fall back to their raw FourCC string.
public func codecName(forSubtype subtype: UInt32) -> String {
    switch subtype {
    case 0x61616320: return "AAC"              // 'aac '
    case 0x2E6D7033: return "MP3"              // '.mp3'
    case 0x616C6163: return "Apple Lossless"   // 'alac'
    case 0x666C6163: return "FLAC"             // 'flac'
    case 0x6C70636D: return "PCM"              // 'lpcm'
    case 0x756C6177: return "µ-Law"             // 'ulaw'
    default: return fourCharCodeToString(subtype)
    }
}