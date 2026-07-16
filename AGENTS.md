# music-info-bar

## Purpose

macOS menu-bar-only app that detects the currently playing track and shows its
metadata in the menu bar: title, artist, album, **file format**, **bitrate** (kbps),
and the source app. It also inspects any local audio file on demand. No controls —
display only.

## Ownership

Swift Package Manager executable target, bundled into a menu-bar-only `.app` via
`bundle.sh`. No Xcode project, no signing, no sandbox. Links the **private
MediaRemote framework** (see below) — not App Store-safe, fine for local use.

## Local Contracts

- SPM package via `Package.swift`. Three targets:
  - `MusicInfoCore` (library) — pure `NowPlaying` + `FileMetadata` structs,
    `NowPlayingParser`, `codecName`, `fourCharCodeToString`. No AppKit. `Sendable`.
  - `MusicInfoBar` (executable) — the menu bar app; depends on `MusicInfoCore`.
    `linkerSettings` weak-links `-framework MediaRemote` from
    `/System/Library/PrivateFrameworks` (cross-app detection).
  - `SelfTest` (executable) — runnable self-check; depends on `MusicInfoCore`.
- App sources in `Sources/MusicInfoBar/`:
  - `MusicInfoBarApp.swift` — `@main` SwiftUI `App` with `MenuBarExtra` (`.menu` style).
    Owns `NowPlayingModel` as an App-scope `@StateObject` and injects it into
    `NowPlayingView`. The model MUST live at App scope, not in the menu content:
    `.menu` style tears down its content when the menu closes, which would release
    a content-owned model and stop the polling timer.
  - `NowPlayingModel.swift` — `@MainActor` `ObservableObject`; polls Music.app,
    Spotify, QuickTime, VLC, IINA via `NSAppleScript` every 3s, falls back to
    `MediaRemote.snapshot()` for any other player; only AppleScript-addresses an app
    if already running (avoids auto-launching it); VLC/IINA file paths feed
    `AVFoundationInspector`; prompts for Accessibility once (for IINA window title)
    via `AXIsProcessTrustedWithOptions`. Hosts the AVFoundation file inspector.
    Free helpers: `runAppleScript(_)` returns a list; `runAppleScriptString(_)`
    returns a single string (used for IINA's System Events window title).
  - `MediaRemote.swift` — cross-app now-playing via the private MediaRemote framework.
    Functions declared with `@_silgen_name` and **`@escaping @convention(block)`**
    (the `@escaping` is mandatory: without it Swift treats the block as `@noescape`,
    the framework `Block_copy`s it, and the runtime traps with "closure argument
    passed as @noescape to Objective-C has escaped"). NSString key globals are read
    via `dlsym` with stable literal fallbacks.
  - `AVFoundationInspector.swift` — `inspect(url) async -> FileMetadata`; reads
    container (extension), codec (`codecName`), bitrate (`estimatedDataRate`),
    sample rate (`AudioStreamBasicDescription.mSampleRate`), duration via AVFoundation.
- `Sources/MusicInfoCore/NowPlaying.swift` — `NowPlaying` struct (incl. `filePath`)
  + `NowPlayingParser` enum (`parseMusic`/`parseSpotify`/`parseQuickTime`/`parseVLC`).
  Pure, unit-tested.
- `Sources/MusicInfoCore/FileMetadata.swift` — `FileMetadata` struct + `codecName` /
  `fourCharCodeToString`. Pure, unit-tested.
- `Sources/SelfTest/main.swift` — `swift run SelfTest`; 46 assertions covering all
  parsers, codec/fourCC mapping, and partial/empty inputs.
- `Resources/Info.plist` — app bundle Info.plist with `LSUIElement=true` (no Dock icon)
  and `NSAppleEventsUsageDescription` (automation permission prompt text).
- `bundle.sh` — `swift build -c release`, wraps binary into `build/MusicInfoBar.app`.
- Tests: pure logic covered by `SelfTest`; the live AppleScript / MediaRemote / UI
  path is verified by launching the app and playing a track (the app is its own check).

## How it detects

Detection runs every 3s in priority order; first source that reports "playing" wins.

1. **Music.app** (Apple Music + local library), only if running: AppleScript returns
   `[name, artist, album, bitRate, kind, duration, position]`. `kind` is the file
   format (e.g. "Apple Music AAC audio file", "MPEG audio file", "Apple Lossless audio
   file"). `bit rate` is the encoded/stream bitrate in kbps. `{}` = not playing.
   Only source that exposes **real file format + bitrate**.
2. **Spotify**, only if running: AppleScript returns `[name, artist, album, position]`.
   Spotify does not expose bitrate/file format → Format/Bitrate show "—".
3. **QuickTime Player**, only if running: AppleScript returns
   `[name, duration, position]`. Title is the file name. No artist/album/bitrate/format
   exposed → Format/Bitrate show "—".
4. **VLC**, only if running: AppleScript returns `[name, path, duration, position]`.
   `path` is the local file → the model runs `AVFoundationInspector` on it to fill real
   **format (codec) + bitrate**.
5. **IINA**, only if running: IINA has no AppleScript dictionary, doesn't publish to
   MediaRemote, doesn't expose a CGWindowName, and its `iinaLastPlayedFilePath` pref is
   stale (not updated on track change). The only reliable current-track signal is its
   window title, read via System Events `tell process "IINA" → title of window 1`
   (`runAppleScriptString`). This **requires Accessibility permission** — the app
   auto-prompts via `AXIsProcessTrustedWithOptions` when IINA is running and not trusted;
   the user grants it once in System Settings → Privacy & Security → Accessibility.
   Format/Bitrate show "—" (no reliable current file path without IINA's IPC server).
6. **Any other player** (browsers playing web media, etc.) via the private MediaRemote
   framework, best-effort: title/artist/album/duration/source-app name. Only sees apps
   that publish to the global now-playing slot; local-file players like QuickTime/IINA do
   NOT publish, which is why per-player AppleScript (steps 3–5) is the primary path.
   Format/Bitrate show "—" (MediaRemote does not expose the file).

The model only AppleScript-addresses an app if `NSWorkspace` reports it running —
`tell application "X"` would otherwise launch it, which a background app must not do.

## File inspector ("Inspect file…")

Independent of playback detection. `NSOpenPanel` (UTType `.audio`) → AVFoundation
reads the file directly: container (file extension), codec (`codecName` mapping
CoreAudio FourCCs: AAC/MP3/ALAC/FLAC/PCM/µ-Law, else raw FourCC), bitrate
(`estimatedDataRate` bps → kbps), sample rate (`mSampleRate`), duration. This is how
you get real format/bitrate for a local file playing in a player that doesn't expose
it (VLC, browsers) — point the inspector at the file.

## Private MediaRemote framework

Linked via `Package.swift` `linkerSettings` (`-F/System/Library/PrivateFrameworks
-framework MediaRemote`). Only `MRMediaRemoteGetNowPlayingInfo` and
`MRMediaRemoteGetNowPlayingApplicationDisplayName` are used. **Do NOT** use
`MRMediaRemoteGetNowPlayingApplicationIsPlaying` / `MRMediaRemoteGetAnyApplicationIsPlaying`
(segfault with a `UInt8` block) or `MRMediaRemoteRegisterForNowPlayingNotifications`
(causes crashes on subsequent ticks). Block parameters MUST be declared
`@escaping @convention(block)` or the runtime traps. Best-effort only: only sees
apps that publish to the global now-playing slot (Spotify, browsers playing web
media, …); local-file players (QuickTime, IINA) do NOT publish — handled via
AppleScript in `NowPlayingModel` instead. Not App Store-safe; fine for local.

## Work Guidance

- Build + bundle: `bash bundle.sh` → `build/MusicInfoBar.app`.
- Build only (debug): `swift build`.
- Self-test (pure logic): `swift run SelfTest` → 46 assertions.
- Run: `open build/MusicInfoBar.app`.
- First launch prompts for automation permission to control Music.app / Spotify.app
  (granted in System Settings > Privacy & Security > Automation). If denied,
  Music/Spotify AppleScript fails and the app falls back to MediaRemote
  (title/artist/album/source only, no format/bitrate).
- IINA detection needs **Accessibility** permission (System Settings > Privacy &
  Security > Accessibility > enable Music Info Bar). The app auto-prompts once
  when IINA is running and permission is missing. Without it, IINA shows as "no
  music playing". Format/bitrate for IINA stay "—" (its `iinaLastPlayedFilePath` pref
  is stale; enable IINA's mpv `input-ipc-server` for live file path if needed).
- Diagnostics: `launchctl setenv MIB_DEBUG 1; open build/MusicInfoBar.app` makes each
  refresh write the detected `NowPlaying` to `/tmp/mib-debug.log`.
- No linting configured.