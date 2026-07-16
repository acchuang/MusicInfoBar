# Music Info Bar

A macOS menu-bar-only app that detects the currently playing music and shows its
metadata — title, artist, album, **file format**, **bitrate**, and the source app —
plus an on-demand inspector for any local audio file. No playback controls; display
only. Runs as a menu-bar item (`LSUIElement`, no Dock icon).

Click the ♪ icon in the menu bar to see the now-playing track and (format/bitrate
where available), or **Inspect file…** to read a local file's real
container/codec/bitrate/sample-rate/duration via AVFoundation.

## Supported sources

Detection polls every 3 s, first source that reports "playing" wins:

| Source | How | Title | Format | Bitrate |
|---|---|---|---|---|
| **Music.app** (Apple Music + local library) | AppleScript | ✅ | ✅ (`kind`) | ✅ (`bit rate`, kbps) |
| **Spotify** | AppleScript | ✅ | — | — |
| **QuickTime Player** | AppleScript | ✅ (filename) | — | — |
| **VLC** | AppleScript (reads file `path`) | ✅ | ✅ (AVFoundation) | ✅ (AVFoundation) |
| **IINA** | System Events window title (needs Accessibility) | ✅ | — | — |
| **Other players** (browsers playing web media, …) | private MediaRemote framework (best-effort) | ✅ | — | — |

Music.app is the only source that exposes the real file format + bitrate directly.
VLC gets it by handing its file path to AVFoundation. IINA has no AppleScript
dictionary and doesn't publish to MediaRemote, so only its window title (current
track) is shown — format/bitrate stay "—" for IINA unless you enable its mpv IPC
server (not wired up here).

## Build & run

```bash
cd music-info-bar
bash bundle.sh            # swift build -c release + wrap into build/MusicInfoBar.app
open build/MusicInfoBar.app
```

Build only: `swift build`. Self-test: `swift run SelfTest` (46 assertions on the
pure parsers and codec/FourCC mapping).

Requires macOS 14+. No signing, no sandbox — fine for local use, not App Store-safe
(links the private `MediaRemote` framework).

## Permissions (one-time)

- **Automation** — on first launch, allow Music Info Bar to control Music.app /
  Spotify in *System Settings → Privacy & Security → Automation*. Without it, those
  fall back to MediaRemote (title/source only).
- **Accessibility** — needed only for **IINA** (reading its window title). The app
  auto-prompts via `AXIsProcessTrustedWithOptions` when IINA is running and permission
  is missing. Grant it in *System Settings → Privacy & Security → Accessibility*.

## Diagnostics

```bash
launchctl setenv MIB_DEBUG 1
open build/MusicInfoBar.app
tail -f /tmp/mib-debug.log     # one line per refresh: which source matched
tail -f /tmp/mib-mr.log        # raw MediaRemote info-dict dump
launchctl unsetenv MIB_DEBUG
```

## Project layout

```
Package.swift
Sources/
  MusicInfoCore/          # pure, unit-tested: NowPlaying + NowPlayingParser,
                          # FileMetadata + codecName/fourCharCodeToString
  MusicInfoBar/           # the app: SwiftUI MenuBarExtra, NowPlayingModel,
                          # MediaRemote (private framework), AVFoundationInspector
  SelfTest/               # swift run SelfTest
Resources/Info.plist      # LSUIElement=true, NSAppleEventsUsageDescription
bundle.sh                 # build + wrap into .app
AGENTS.md                 # DOX contract for the project
```

## Caveats / known limitations

- IINA shows the current track but not format/bitrate or play/pause (its
  `iinaLastPlayedFilePath` pref is stale on track change; window title doesn't
  reflect state). Enabling IINA's `input-ipc-server` would give the live file path
  → real format/bitrate + accurate play/pause.
- The MediaRemote fallback only sees apps that publish to the system now-playing slot
  (Spotify, browsers). Local-file players (QuickTime, IINA) don't publish, so they're
  detected via per-player AppleScript instead.
- The MediaRemote block calls have no timeout; in practice the daemon always replies.