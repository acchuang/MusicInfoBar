import Foundation
import AppKit
import MusicInfoCore

// Private MediaRemote functions, declared via @_silgen_name. The `@escaping` on the
// block parameters is mandatory: without it Swift treats them as `@noescape`, the
// framework Block_copy's the stack block, and the runtime traps with
// "closure argument passed as @noescape to Objective-C has escaped".
// Linked via `-framework MediaRemote` (see Package.swift linkerSettings).
//
// Only GetNowPlayingInfo + GetNowPlayingApplicationDisplayName are used: the
// IsPlaying variants segfault with a UInt8 block, and RegisterForNowPlayingNotifications
// causes crashes on subsequent ticks. MediaRemote is best-effort here — it only sees
// apps that publish to the global now-playing slot (Spotify, browsers playing web
// media, etc.); local-file players like QuickTime do NOT publish, so per-player
// AppleScript (see NowPlayingModel) is the primary detection for those.
@_silgen_name("MRMediaRemoteGetNowPlayingInfo")
private func mrGetNowPlayingInfo(_ queue: DispatchQueue, _ handler: @escaping @convention(block) (NSDictionary?) -> Void)

@_silgen_name("MRMediaRemoteGetNowPlayingApplicationDisplayName")
private func mrGetApplicationDisplayName(_ queue: DispatchQueue, _ handler: @escaping @convention(block) (NSString?) -> Void)

enum MediaRemote {

    private static var debug: Bool { ProcessInfo.processInfo.environment["MIB_DEBUG"] != nil }

    private struct MRFields: Sendable {
        var title = ""
        var artist = ""
        var album = ""
        var duration = 0.0
        var rate = 0.0
        var keyCount = 0
        var rawDump = ""
    }

    private struct Keys: Sendable {
        let title: String; let artist: String; let album: String
        let dur: String; let rate: String
    }

    private static func stringKey(_ symbol: String, _ fallback: String) -> String {
        guard let h = dlopen("/System/Library/PrivateFrameworks/MediaRemote.framework/MediaRemote", RTLD_NOW),
              let s = dlsym(h, symbol) else { return fallback }
        return s.assumingMemoryBound(to: NSString.self).pointee as String
    }

    private static func doubleValue(_ any: Any?) -> Double {
        if let n = any as? NSNumber { return n.doubleValue }
        if let d = any as? Double { return d }
        return 0
    }

    /// Best-effort: returns the now-playing track if a player has published to the
    /// global now-playing slot AND reports a title, else nil. Does not crash.
    static func snapshot() async -> NowPlaying? {
        let keys = Keys(
            title: stringKey("kMRMediaRemoteNowPlayingInfoTitle", "title"),
            artist: stringKey("kMRMediaRemoteNowPlayingInfoArtist", "artist"),
            album: stringKey("kMRMediaRemoteNowPlayingInfoAlbum", "album"),
            dur: stringKey("kMRMediaRemoteNowPlayingInfoDuration", "duration"),
            rate: stringKey("kMRMediaRemoteNowPlayingInfoPlaybackRate", "playbackRate")
        )

        let fields = await awaitInfo(keys)

        if debug {
            var lines = ["\(Date()) mr snapshot keys=\(fields.keyCount) rate=\(fields.rate) title=\"\(fields.title)\""]
            if !fields.rawDump.isEmpty { lines.append(fields.rawDump) }
            try? (lines.joined(separator: "\n") + "\n").write(toFile: "/tmp/mib-mr.log", atomically: false, encoding: .utf8)
        }

        // Require a title and a positive playbackRate (the reliable "is playing"
        // signal). Requiring only keyCount>0 would show a paused track as playing.
        guard !fields.title.isEmpty, fields.rate > 0 else { return nil }

        var p = NowPlaying()
        p.isPlaying = true
        p.title = fields.title
        p.artist = fields.artist
        p.album = fields.album
        if fields.duration > 0 { p.duration = String(format: "%.0f", fields.duration) }

        let name: String? = await withCheckedContinuation { cont in
            mrGetApplicationDisplayName(DispatchQueue.global()) { s in
                cont.resume(returning: s as String?)
            }
        }
        p.appName = name ?? "Now Playing"
        return p
    }

    private static func awaitInfo(_ keys: Keys) async -> MRFields {
        await withCheckedContinuation { cont in
            mrGetNowPlayingInfo(DispatchQueue.global()) { d in
                let dict = (d as? [String: Any]) ?? [:]
                var f = MRFields()
                f.title = (dict[keys.title] as? String) ?? ""
                f.artist = (dict[keys.artist] as? String) ?? ""
                f.album = (dict[keys.album] as? String) ?? ""
                f.duration = doubleValue(dict[keys.dur])
                f.rate = doubleValue(dict[keys.rate])
                f.keyCount = dict.count
                if MediaRemote.debug {
                    var lines = ["  raw keys=\(dict.count):"]
                    for (k, v) in dict.sorted(by: { $0.key < $1.key }) {
                        lines.append("    \(k) = \(v)")
                    }
                    f.rawDump = lines.joined(separator: "\n")
                }
                cont.resume(returning: f)
            }
        }
    }
}