import Foundation
import AppKit
import UniformTypeIdentifiers
import ApplicationServices
import MusicInfoCore

/// Polls Music.app and Spotify via AppleScript every few seconds and publishes the
/// playing track's metadata. Falls back to the private MediaRemote framework for any
/// other player (VLC, browsers, QuickTime, …). Music.app is the only source that
/// exposes real file format + bitrate; Spotify reports track identity only; other
/// players report track identity + source via MediaRemote (no format/bitrate).
///
/// AppleScript runs synchronously on the main thread — fast (<50ms) and local,
/// acceptable at a 3s cadence. Move to a background queue if it ever causes UI jank.
@MainActor
final class NowPlayingModel: ObservableObject {
    @Published var info = NowPlaying()
    @Published var inspectedFile: FileMetadata?

    private var timer: Timer?
    private let interval: TimeInterval = 3

    init() { start() }

    func start() {
        guard timer == nil else { return }
        // IINA detection reads its window title via System Events, which needs
        // Accessibility permission. Prompt for it once if IINA is running.
        if !AXIsProcessTrusted(), isRunning("com.colliderli.iina") {
            let opts: CFDictionary = ["AXTrustedCheckOptionPrompt" as String: kCFBooleanTrue] as CFDictionary
            _ = AXIsProcessTrustedWithOptions(opts)
        }
        Task { await refresh() }
        let t = Timer(timeInterval: interval, repeats: true) { [weak self] _ in
            Task { @MainActor in await self?.refresh() }
        }
        RunLoop.main.add(t, forMode: .common)
        timer = t
    }

    func refresh() async {
        // Only address an app if it is already running — `tell application "X"`
        // would otherwise launch it, which a background menu bar app must not do.
        if isRunning("com.apple.Music") {
            let music = runAppleScript(Self.musicScript)
            if music.count >= 7 {
                info = NowPlayingParser.parseMusic(music)
                Self.debugLog("music: \(info)")
                return
            } else { Self.debugLog("music script returned \(music.count) items") }
        }
        if isRunning("com.spotify.client") {
            let spotify = runAppleScript(Self.spotifyScript)
            if spotify.count >= 4 {
                info = NowPlayingParser.parseSpotify(spotify)
                Self.debugLog("spotify: \(info)")
                return
            }
        }
        if isRunning("com.apple.QuickTimePlayerX") {
            let qt = runAppleScript(Self.quicktimeScript)
            if qt.count >= 3 {
                info = NowPlayingParser.parseQuickTime(qt)
                Self.debugLog("quicktime: \(info)")
                return
            }
        }
        if isRunning("org.videolan.vlc") {
            let vlc = runAppleScript(Self.vlcScript)
            if vlc.count >= 4 {
                var v = NowPlayingParser.parseVLC(vlc)
                // VLC exposes the file path — read real format/bitrate via AVFoundation.
                if !v.filePath.isEmpty {
                    let fd = await AVFoundationInspector.inspect(URL(fileURLWithPath: v.filePath))
                    v.format = fd.codec.isEmpty ? fd.container : fd.codec
                    v.bitRate = fd.bitRate
                }
                info = v
                Self.debugLog("vlc: \(info)")
                return
            }
        }
        // IINA: no AppleScript dict, doesn't publish to MediaRemote, and its
        // iinaLastPlayedFilePath pref is stale (not updated on track change).
        // The reliable current-track signal is its window title via System Events
        // (requires Accessibility permission). Format/bitrate stay blank (no reliable
        // current file path without IINA's IPC server).
        if isRunning("com.colliderli.iina") {
            let title = runAppleScriptString(Self.iinaScript) ?? ""
            if !title.isEmpty {
                var p = NowPlaying()
                p.appName = "IINA"
                p.isPlaying = true
                p.title = title
                info = p
                Self.debugLog("iina: \(info)")
                return
            }
        }
        // Fallback: any other player reporting now-playing to the system.
        if let mr = await MediaRemote.snapshot() {
            info = mr
            Self.debugLog("mediaRemote: \(info)")
            return
        }
        Self.debugLog("nothing playing")
        if info.isPlaying { info = NowPlaying() }
    }

    private static func debugLog(_ msg: String) {
        guard ProcessInfo.processInfo.environment["MIB_DEBUG"] != nil else { return }
        let line = "\(Date()) \(msg)\n"
        let url = URL(fileURLWithPath: "/tmp/mib-debug.log")
        if let h = try? FileHandle(forWritingTo: url) {
            h.seekToEndOfFile()
            if let data = line.data(using: .utf8) { h.write(data) }
            h.closeFile()
        } else {
            try? line.write(to: url, atomically: true, encoding: .utf8)
        }
    }

    private func isRunning(_ bundleId: String) -> Bool {
        NSWorkspace.shared.runningApplications.contains { $0.bundleIdentifier == bundleId }
    }

    // MARK: - File inspector

    func pickFile() {
        let panel = NSOpenPanel()
        panel.allowedContentTypes = [.audio]
        panel.allowsMultipleSelection = false
        panel.canChooseDirectories = false
        panel.canChooseFiles = true
        panel.title = "Inspect audio file"
        panel.begin { [weak self] resp in
            guard resp == .OK, let url = panel.url else { return }
            Task { @MainActor in
                self?.inspectedFile = await AVFoundationInspector.inspect(url)
            }
        }
    }

    func clearInspectedFile() { inspectedFile = nil }

    // MARK: - Scripts

    /// Returns [name, artist, album, bitRate, kind, duration, position]; {} when not playing.
    static let musicScript = """
    tell application "Music"
        if player state is not playing then return {}
        set t to current track
        set theName to ""
        set theArtist to ""
        set theAlbum to ""
        set theKind to ""
        set theBit to ""
        set theDur to 0
        try
            set theName to name of t
        end try
        try
            set theArtist to artist of t
        end try
        try
            set theAlbum to album of t
        end try
        try
            set theKind to kind of t
        end try
        try
            set theBit to bit rate of t
        end try
        try
            set theDur to duration of t
        end try
        return {theName, theArtist, theAlbum, theBit, theKind, theDur, (player position)}
    end tell
    """

    /// Returns [name, artist, album, position]; {} when not playing. Spotify does not expose bitrate/kind.
    static let spotifyScript = """
    tell application "Spotify"
        if player state is not playing then return {}
        set t to current track
        set theName to ""
        set theArtist to ""
        set theAlbum to ""
        try
            set theName to name of t
        end try
        try
            set theArtist to artist of t
        end try
        try
            set theAlbum to album of t
        end try
        return {theName, theArtist, theAlbum, (player position)}
    end tell
    """

    /// QuickTime Player returns [name, duration, position]; {} when not playing.
    static let quicktimeScript = """
    tell application "QuickTime Player"
        if not (exists document 1) then return {}
        set d to document 1
        if not (playing of d) then return {}
        return {name of d, (duration of d as string), (current time of d as string)}
    end tell
    """

    /// VLC returns [name, path, duration, position]; {} when not playing.
    static let vlcScript = """
    tell application "VLC"
        if not playing then return {}
        set i to current item
        set thePath to ""
        try
            set thePath to path of i
        end try
        return {name of i, thePath, (duration of i as string), (time of i as string)}
    end tell
    """

    /// IINA returns its window title (the current track name) via System Events, or
    /// "" if no media window / Accessibility permission not granted.
    static let iinaScript = """
    tell application "System Events"
        tell process "IINA"
            if not (exists window 1) then return ""
            return title of window 1
        end tell
    end tell
    """
}

/// Runs an AppleScript and returns its result as a list of strings.
/// Empty list = script returned {} (not playing), errored, or a non-list result.
func runAppleScript(_ source: String) -> [String] {
    guard let script = NSAppleScript(source: source) else { return [] }
    var errorInfo: NSDictionary?
    let result = script.executeAndReturnError(&errorInfo)
    guard errorInfo == nil else { return [] }
    // typeAEList == 'list' == 0x6C697374
    guard result.descriptorType == 0x6C697374 else { return [] }
    let count = result.numberOfItems
    guard count > 0 else { return [] }
    var out: [String] = []
    for i in 1...count {
        out.append(result.atIndex(i)?.stringValue ?? "")
    }
    return out
}

/// Runs an AppleScript that returns a single string value, or nil on error.
func runAppleScriptString(_ source: String) -> String? {
    guard let script = NSAppleScript(source: source) else { return nil }
    var errorInfo: NSDictionary?
    let result = script.executeAndReturnError(&errorInfo)
    guard errorInfo == nil else { return nil }
    return result.stringValue
}