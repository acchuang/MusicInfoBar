import Foundation
import MusicInfoCore

// Self-test for the shipped parsers. Run: swift run SelfTest
// Exits 0 on pass, 1 on any failure.
@main
struct SelfTest {
    static func main() {
        var passed = 0
        var failed = 0
        func check(_ name: String, _ cond: Bool) {
            if cond { passed += 1; print("  ok   - \(name)") }
            else { failed += 1; print("  FAIL - \(name)") }
        }

        // --- Music: full 7-item list ---
        let m = NowPlayingParser.parseMusic(
            ["Blackbird", "The Beatles", "The White Album", "256", "AAC audio file", "233.5", "12.0"]
        )
        check("music title", m.title == "Blackbird")
        check("music artist", m.artist == "The Beatles")
        check("music album", m.album == "The White Album")
        check("music bitrate", m.bitRate == "256")
        check("music format", m.format == "AAC audio file")
        check("music duration", m.duration == "233.5")
        check("music position", m.position == "12.0")
        check("music app", m.appName == "Music")
        check("music playing", m.isPlaying)

        // --- Music: empty / partial = not playing ---
        check("music empty not playing", !NowPlayingParser.parseMusic([]).isPlaying)
        let partial = NowPlayingParser.parseMusic(["X", "Y"])
        check("music partial not playing", !partial.isPlaying)
        check("music partial no title", partial.title == "")

        // --- Spotify: full 4-item list ---
        let s = NowPlayingParser.parseSpotify(
            ["Blinding Lights", "The Weeknd", "After Hours", "45.0"]
        )
        check("spotify title", s.title == "Blinding Lights")
        check("spotify artist", s.artist == "The Weeknd")
        check("spotify album", s.album == "After Hours")
        check("spotify position", s.position == "45.0")
        check("spotify app", s.appName == "Spotify")
        check("spotify playing", s.isPlaying)
        check("spotify bitrate unknown", s.bitRate == "")
        check("spotify format unknown", s.format == "")

        // --- Spotify: empty / partial = not playing ---
        check("spotify empty not playing", !NowPlayingParser.parseSpotify([]).isPlaying)
        check("spotify partial not playing", !NowPlayingParser.parseSpotify(["a"]).isPlaying)

        // --- Field values with empty strings (failed `try` blocks) still parse ---
        let sparse = NowPlayingParser.parseMusic(["Untitled", "", "", "", "", "0", "0"])
        check("music sparse keeps title", sparse.title == "Untitled")
        check("music sparse playing", sparse.isPlaying)
        check("music sparse empty bitrate", sparse.bitRate == "")

        // --- fourCharCodeToString / codecName ---
        check("fourcc aac", fourCharCodeToString(0x61616320) == "aac ")
        check("fourcc flac", fourCharCodeToString(0x666C6163) == "flac")
        check("codec aac", codecName(forSubtype: 0x61616320) == "AAC")
        check("codec mp3", codecName(forSubtype: 0x2E6D7033) == "MP3")
        check("codec alac", codecName(forSubtype: 0x616C6163) == "Apple Lossless")
        check("codec flac", codecName(forSubtype: 0x666C6163) == "FLAC")
        check("codec lpcm", codecName(forSubtype: 0x6C70636D) == "PCM")
        check("codec unknown falls back to fourcc", codecName(forSubtype: 0x41424344) == "ABCD")

        // --- QuickTime: 3-item list ---
        let qt = NowPlayingParser.parseQuickTime(["04 All Blues.m4a", "337.5", "12.0"])
        check("quicktime title", qt.title == "04 All Blues.m4a")
        check("quicktime app", qt.appName == "QuickTime Player")
        check("quicktime playing", qt.isPlaying)
        check("quicktime duration", qt.duration == "337.5")
        check("quicktime position", qt.position == "12.0")
        check("quicktime empty not playing", !NowPlayingParser.parseQuickTime([]).isPlaying)
        check("quicktime partial not playing", !NowPlayingParser.parseQuickTime(["x"]).isPlaying)

        // --- VLC: 4-item list with path ---
        let vlc = NowPlayingParser.parseVLC(["song", "/path/to/song.flac", "200.0", "45.0"])
        check("vlc title", vlc.title == "song")
        check("vlc app", vlc.appName == "VLC")
        check("vlc filepath", vlc.filePath == "/path/to/song.flac")
        check("vlc playing", vlc.isPlaying)
        check("vlc empty not playing", !NowPlayingParser.parseVLC([]).isPlaying)
        check("vlc partial not playing", !NowPlayingParser.parseVLC(["x"]).isPlaying)

        print("\n\(passed) passed, \(failed) failed")
        exit(failed == 0 ? 0 : 1)
    }
}