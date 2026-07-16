import Foundation
import AVFoundation
import CoreMedia
import MusicInfoCore

/// Reads real file-level metadata (container, codec, bitrate, sample rate, duration)
/// from any local audio file via AVFoundation. Used by the "Inspect file…" menu item.
enum AVFoundationInspector {
    static func inspect(_ url: URL) async -> FileMetadata {
        var fd = FileMetadata()
        fd.name = url.lastPathComponent
        fd.container = url.pathExtension.uppercased()

        let asset = AVAsset(url: url)
        do {
            let dur = try await asset.load(.duration)
            let secs = CMTimeGetSeconds(dur)
            if secs.isFinite && secs > 0 { fd.duration = String(format: "%.1f", secs) }

            let tracks = try await asset.load(.tracks)
            guard let audio = tracks.first(where: { $0.mediaType == .audio }) else { return fd }

            // estimatedDataRate is bits/sec.
            let bps = try await audio.load(.estimatedDataRate)
            if bps > 0 { fd.bitRate = "\(Int(bps / 1000))" }

            let descs = try await audio.load(.formatDescriptions) as [Any]
            guard let first = descs.first else { return fd }
            // Audio-track format descriptions are always CMFormatDescription.
            let desc = first as! CMFormatDescription
            fd.codec = codecName(forSubtype: CMFormatDescriptionGetMediaSubType(desc))
            if let asbd = CMAudioFormatDescriptionGetStreamBasicDescription(desc) {
                fd.sampleRate = "\(Int(asbd.pointee.mSampleRate))"
            }
        } catch {
            // leave fields blank — UI shows "—"
        }
        return fd
    }
}