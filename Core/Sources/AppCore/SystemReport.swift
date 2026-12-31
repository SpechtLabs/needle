import Foundation

/// Decides when the system hears about the music again.
///
/// The lock screen and a car count on by themselves from the last message. So a jump is said at once and without a
/// pause in between, and looked at again a moment later, in case the sound came back at another time than expected.
/// Saying the same again would be useless: the system drops a message that tells it nothing new. Every message is made
/// when it's sent, never kept for later.
@MainActor final class SystemReport {
    struct Info: Equatable { var title, artist, album: String; var duration, position: Double; var isPlaying: Bool; var index, count: Int; var artworkID: String? }
    enum Motion { case paused, playing, waiting }
    struct Timing { var check = 1.0, slack = 0.25 }

    private let read: () -> (Info, Motion)?, write: (Info?) -> Void, timing: Timing
    private var sent: (info: Info, at: ContinuousClock.Instant)?
    private var waitingSince: ContinuousClock.Instant?, wasMoving = false
    private var checking: Task<Void, Never>?

    /// `read` says what's true now, `write` hands it to the system.
    init(timing: Timing = Timing(), read: @escaping () -> (Info, Motion)?, write: @escaping (Info?) -> Void) { self.timing = timing; self.read = read; self.write = write }
    deinit { checking?.cancel() }

    /// Something about the music may have changed.
    func changed() { if send(always: false) || waitingSince != nil { checkLater() } }
    /// The same music, but the system should look again, for instance because its cover is here.
    func again() { send(always: true) }

    private static func seconds(_ d: Duration) -> Double { Double(d.components.seconds) + Double(d.components.attoseconds) / 1e18 }

    /// True if a message went out.
    @discardableResult private func send(always: Bool) -> Bool {
        guard let (music, motion) = read() else {
            checking?.cancel(); checking = nil; waitingSince = nil; wasMoving = false
            if sent != nil || always { sent = nil; write(nil); return true }
            return false
        }
        var info = music
        let now = ContinuousClock.now
        switch motion {
        case .playing: waitingSince = nil; wasMoving = true; info.isPlaying = true
        case .paused: waitingSince = nil; wasMoving = false; info.isPlaying = false
        case .waiting:
            // After a jump the sound is back in a moment. That isn't a pause, unless it lasts.
            let since = waitingSince ?? now; waitingSince = since
            info.isPlaying = wasMoving && Self.seconds(now - since) < timing.check * 0.9
        }
        if !always, let s = sent {
            var expected = s.info
            if expected.isPlaying { expected.position += Self.seconds(now - s.at) }
            // Only a running clock can be a little off. Paused, every difference is a jump.
            let isOff = abs(expected.position - info.position) > (expected.isPlaying ? timing.slack : 0.001)
            expected.position = info.position
            if expected == info, !isOff { return false }
        }
        sent = (info, now); write(info)
        return true
    }

    private func checkLater() {
        checking?.cancel(); checking = nil
        guard let (_, motion) = read(), motion != .paused else { return }
        checking = Task { [weak self, timing] in
            try? await Task.sleep(for: .seconds(timing.check))
            if !Task.isCancelled { self?.send(always: false) }
        }
    }
}
