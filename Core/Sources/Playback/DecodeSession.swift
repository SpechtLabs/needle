import Foundation
import Storage

/// Decodes one song on a thread of its own, a little ahead of whoever takes the chunks. The thread may wait for bytes;
/// the taker never blocks.
final class DecodeSession: @unchecked Sendable {
    enum Next { case chunk(Chunk), end, failed(Error) }

    let file: SongFile
    private let ticket = SongFile.Ticket()
    private let condition = NSCondition()
    private var ready: [Next] = [], cancelled = false, _format: SoundFormat?
    private var waiting: CheckedContinuation<Next?, Never>?
    private static let ahead = 8

    init(file: SongFile, from frame: @escaping @Sendable (Int) -> Int) {
        self.file = file
        let t = Thread { [self] in run(frame) }
        t.name = "needle.decode"; t.qualityOfService = .userInitiated
        t.start()
    }

    /// Known once the first bytes are here.
    var format: SoundFormat? { condition.withLock { _format } }

    private func run(_ frame: (Int) -> Int) {
        do {
            let r = try openReader(file, ticket: ticket)
            condition.withLock { _format = r.format }
            let start = frame(r.format.rate)
            if start > 0 { try r.seek(to: start) }
            while let c = try r.read() { guard put(.chunk(c)) else { return } }
            _ = put(.end)
        } catch { _ = put(.failed(error)) }
    }

    /// False when nobody wants more.
    private func put(_ n: Next) -> Bool {
        condition.lock(); defer { condition.unlock() }
        while !cancelled, ready.count >= Self.ahead { condition.wait() }
        if cancelled { return false }
        if let w = waiting { waiting = nil; w.resume(returning: n) } else { ready.append(n) }
        return true
    }

    /// The next piece, or nil after ``cancel()``. One taker at a time.
    func next() async -> Next? {
        await withCheckedContinuation { k in
            condition.lock(); defer { condition.unlock() }
            if cancelled { k.resume(returning: nil) } else if !ready.isEmpty { k.resume(returning: ready.removeFirst()); condition.broadcast() } else { waiting = k }
        }
    }

    func cancel() {
        condition.lock()
        cancelled = true; ready = []
        let w = waiting; waiting = nil
        condition.broadcast()
        condition.unlock()
        w?.resume(returning: nil)
        file.cancel(ticket)
    }
}
