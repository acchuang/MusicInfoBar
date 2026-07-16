import SwiftUI

@main
struct MusicInfoBarApp: App {
    // Hoisted to App scope: a model owned by the MenuBarExtra content view would
    // be released when the menu closes (`.menu` style tears down its content),
    // which would stop the polling timer. Owned here, it lives for the app's life.
    @StateObject private var model = NowPlayingModel()

    var body: some Scene {
        MenuBarExtra("Music Info Bar", systemImage: "music.note") {
            NowPlayingView(model: model)
        }
        .menuBarExtraStyle(.menu)
    }
}

struct NowPlayingView: View {
    @ObservedObject var model: NowPlayingModel

    var body: some View {
        nowPlayingSection
        Divider()
        fileSection
        Divider()
        Button("Refresh") { Task { await model.refresh() } }
        Button("Quit") { NSApp.terminate(nil) }
    }

    @ViewBuilder private var nowPlayingSection: some View {
        let p = model.info
        if p.isPlaying {
            Text(p.title.isEmpty ? "♪ Playing" : "♪ \(p.title)")
                .font(.headline)
            if !p.artist.isEmpty { row("Artist", p.artist) }
            if !p.album.isEmpty { row("Album", p.album) }
            Divider()
            row("Format", p.format.isEmpty ? "—" : p.format)
            row("Bitrate", p.bitRate.isEmpty ? "—" : "\(p.bitRate) kbps")
            row("Source", p.appName)
        } else {
            Text("No music playing")
        }
    }

    @ViewBuilder private var fileSection: some View {
        if let f = model.inspectedFile {
            Text("File: \(f.name)").font(.headline)
            row("Container", f.container.isEmpty ? "—" : f.container)
            row("Codec", f.codec.isEmpty ? "—" : f.codec)
            row("Bitrate", f.bitRate.isEmpty ? "—" : "\(f.bitRate) kbps")
            row("Sample rate", f.sampleRate.isEmpty ? "—" : "\(f.sampleRate) Hz")
            row("Duration", f.duration.isEmpty ? "—" : "\(f.duration) s")
            Button("Clear file") { model.clearInspectedFile() }
        } else {
            Button("Inspect file…") { model.pickFile() }
        }
    }

    private func row(_ label: String, _ value: String) -> some View {
        Text("\(label): \(value)").foregroundStyle(.secondary)
    }
}