import Foundation
import Library
import MediaPlayer
#if !os(macOS)
import AVFoundation
import UIKit
#else
import AppKit
#endif

/// Lock screen, Control Center, media keys, headphones: what the system shows and what it asks for.
@MainActor final class SystemPlayer {
    typealias Info = SystemReport.Info

    private var artwork: (id: String, art: MPMediaItemArtwork)?
    private var tokens: [NSObjectProtocol] = []
    unowned let model: AppModel

    init(_ model: AppModel) {
        self.model = model
        let c = MPRemoteCommandCenter.shared()
        func on(_ command: MPRemoteCommand, _ body: @escaping @MainActor (AppModel) async -> Void) {
            command.addTarget { [weak self] _ in
                guard let self else { return .commandFailed }
                Task { @MainActor in await body(self.model) }
                return .success
            }
        }
        on(c.playCommand) { await $0.resume() }
        on(c.pauseCommand) { await $0.pause() }
        on(c.togglePlayPauseCommand) { await $0.toggle() }
        on(c.nextTrackCommand) { await $0.next() }
        on(c.previousTrackCommand) { await $0.previous() }
        c.changePlaybackPositionCommand.addTarget { [weak self] e in
            guard let self, let t = (e as? MPChangePlaybackPositionCommandEvent)?.positionTime else { return .commandFailed }
            Task { @MainActor in await self.model.seek(to: t) }
            return .success
        }
        // Hearts and ratings are given in the app. needle has no dislikes and no bookmarks.
        for unused in [c.likeCommand, c.dislikeCommand, c.bookmarkCommand, c.ratingCommand] as [MPRemoteCommand] { unused.isEnabled = false }
        #if !os(macOS)
        let n = NotificationCenter.default
        tokens.append(n.addObserver(forName: AVAudioSession.interruptionNotification, object: nil, queue: .main) { [weak self] note in
            let type = (note.userInfo?[AVAudioSessionInterruptionTypeKey] as? UInt).flatMap(AVAudioSession.InterruptionType.init)
            let options = AVAudioSession.InterruptionOptions(rawValue: note.userInfo?[AVAudioSessionInterruptionOptionKey] as? UInt ?? 0)
            MainActor.assumeIsolated { self?.interrupted(type, resume: options.contains(.shouldResume)) }
        })
        tokens.append(n.addObserver(forName: AVAudioSession.routeChangeNotification, object: nil, queue: .main) { [weak self] note in
            // Headphones pulled out: the music stops instead of coming out of the speaker.
            let gone = (note.userInfo?[AVAudioSessionRouteChangeReasonKey] as? UInt) == AVAudioSession.RouteChangeReason.oldDeviceUnavailable.rawValue
            MainActor.assumeIsolated { if gone, let m = self?.model { Task { await m.pauseHere() } } }
        })
        #endif
    }

    #if !os(macOS)
    private var wasPlaying = false
    private func interrupted(_ type: AVAudioSession.InterruptionType?, resume: Bool) {
        if type == .began { wasPlaying = model.ownIsPlaying; Task { await model.pauseHere() } } else if resume, wasPlaying { Task { await model.resumeHere() } }
    }
    #endif

    /// Before sound starts. On the Mac there's nothing to ask for.
    func activate() {
        #if !os(macOS)
        let s = AVAudioSession.sharedInstance()
        try? s.setCategory(.playback, mode: .default, policy: .longFormAudio)
        try? s.setActive(true)
        #endif
    }

    /// The picture for an album. A bigger one takes the place of a smaller one.
    func setCover(_ data: Data, for id: String) { if let a = Self.art(data) { artwork = (id, a) } }
    func hasCover(for id: String) -> Bool { artwork?.id == id }

    func show(_ new: Info?) {
        let center = MPNowPlayingInfoCenter.default()
        guard let new else { center.nowPlayingInfo = nil; center.playbackState = .stopped; return }
        var d: [String: Any] = [
            MPMediaItemPropertyTitle: new.title, MPMediaItemPropertyArtist: new.artist, MPMediaItemPropertyAlbumTitle: new.album,
            MPMediaItemPropertyPlaybackDuration: new.duration, MPNowPlayingInfoPropertyElapsedPlaybackTime: new.position,
            MPNowPlayingInfoPropertyPlaybackRate: new.isPlaying ? 1.0 : 0.0, MPNowPlayingInfoPropertyDefaultPlaybackRate: 1.0,
            MPNowPlayingInfoPropertyPlaybackQueueIndex: new.index, MPNowPlayingInfoPropertyPlaybackQueueCount: new.count,
            MPNowPlayingInfoPropertyMediaType: MPNowPlayingInfoMediaType.audio.rawValue,
        ]
        if let a = artwork, a.id == new.artworkID { d[MPMediaItemPropertyArtwork] = a.art }
        center.nowPlayingInfo = d
        center.playbackState = new.isPlaying ? .playing : .paused
    }

    /// The system asks for the picture on a thread of its own, so the closure mustn't belong to the main actor.
    private nonisolated static func art(_ d: Data) -> MPMediaItemArtwork? {
        #if !os(macOS)
        guard let i = Square.isSquare(d) ? UIImage(data: d) : Square.image(d, side: 1400).map({ UIImage(cgImage: $0) }) else { return nil }
        #else
        guard let i = Square.isSquare(d) ? NSImage(data: d) : Square.image(d, side: 1400).map({ NSImage(cgImage: $0, size: .zero) }) else { return nil }
        #endif
        return MPMediaItemArtwork(boundsSize: i.size) { @Sendable _ in i }
    }
}
