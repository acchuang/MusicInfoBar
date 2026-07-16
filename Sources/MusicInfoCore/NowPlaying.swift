import Foundation

/// One snapshot of the currently playing track across supported apps.
public struct NowPlaying: Equatable, Sendable {
    public var appName: String = ""
    public var title: String = ""
    public var artist: String = ""
    public var album: String = ""
    public var bitRate: String = ""   // e.g. "256" (kbps); "" if the app does not expose it
    public var format: String = ""    // Music.app `kind`: "Apple Music AAC audio file", "MPEG audio file", ...
    public var duration: String = ""  // seconds
    public var position: String = ""  // seconds
    public var filePath: String = ""  // local file path when known (VLC) — enables AVFoundation format/bitrate lookup
    public var isPlaying: Bool = false
    public init() {}
}

/// Pure parsers for the AppleScript list results. No AppKit, no I/O — testable.
public enum NowPlayingParser {
    /// Music.app returns [name, artist, album, bitRate, kind, duration, position] (7 items).
    /// {} (empty) or a partial list = not playing.
    public static func parseMusic(_ items: [String]) -> NowPlaying {
        var p = NowPlaying()
        guard items.count >= 7 else { return p }
        p.appName = "Music"
        p.isPlaying = true
        p.title = items[0]
        p.artist = items[1]
        p.album = items[2]
        p.bitRate = items[3]   // kbps integer-as-string, may be ""
        p.format = items[4]    // `kind`
        p.duration = items[5]
        p.position = items[6]
        return p
    }

    /// Spotify returns [name, artist, album, position] (4 items). No bitrate/kind exposed.
    /// {} or partial = not playing.
    public static func parseSpotify(_ items: [String]) -> NowPlaying {
        var p = NowPlaying()
        guard items.count >= 4 else { return p }
        p.appName = "Spotify"
        p.isPlaying = true
        p.title = items[0]
        p.artist = items[1]
        p.album = items[2]
        p.position = items[3]
        // Spotify does not expose bitrate or file format via AppleScript.
        return p
    }

    /// QuickTime Player returns [name, duration, position] (3 items). No artist/album/
    /// bitrate/format exposed. {} or partial = not playing.
    public static func parseQuickTime(_ items: [String]) -> NowPlaying {
        var p = NowPlaying()
        guard items.count >= 3 else { return p }
        p.appName = "QuickTime Player"
        p.isPlaying = true
        p.title = items[0]
        p.duration = items[1]
        p.position = items[2]
        return p
    }

    /// VLC returns [name, path, duration, position] (4 items). `path` enables an
    /// AVFoundation lookup for real format/bitrate (done by the app, not here).
    /// {} or partial = not playing.
    public static func parseVLC(_ items: [String]) -> NowPlaying {
        var p = NowPlaying()
        guard items.count >= 4 else { return p }
        p.appName = "VLC"
        p.isPlaying = true
        p.title = items[0]
        p.filePath = items[1]
        p.duration = items[2]
        p.position = items[3]
        return p
    }
}