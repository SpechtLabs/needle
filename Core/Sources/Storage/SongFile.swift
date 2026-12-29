import Foundation

/// A song's file, which may still be arriving. One writer appends, any number of threads read. A read waits until its
/// bytes are there, so the decoder doesn't have to know that the file isn't complete.
public final class SongFile: @unchecked Sendable {
    public enum State: Sendable, Equatable { case arriving, complete, failed(String) }
    public enum ReadError: Error { case cancelled, broken(String) }

    /// Lets one reader give up without touching the others.
    public final class Ticket: @unchecked Sendable {
        fileprivate var isCancelled = false
        fileprivate weak var file: SongFile?
        public init() {}
    }

    public let song: SongRef
    public let rendition: Rendition
    public let url: URL
    private let condition = NSCondition()
    private let handle: FileHandle
    private var _received: Int
    private var _expected: Int?
    private var _state: State

    /// Opens what's on disk, to be read or continued.
    init(song: SongRef, rendition: Rendition, url: URL, complete: Bool, expected: Int? = nil) throws {
        self.song = song; self.rendition = rendition; self.url = url
        if !FileManager.default.fileExists(atPath: url.path) { FileManager.default.createFile(atPath: url.path, contents: nil) }
        handle = complete ? try FileHandle(forReadingFrom: url) : try FileHandle(forUpdating: url)
        _received = Int(try handle.seekToEnd())
        _expected = complete ? _received : expected
        _state = complete ? .complete : .arriving
    }

    public var received: Int { condition.withLock { _received } }
    public var expected: Int? { condition.withLock { _expected } }
    public var state: State { condition.withLock { _state } }
    public var isComplete: Bool { state == .complete }

    /// How much has arrived, 0 to 1, by the server's length or by an estimate.
    public var fraction: Double {
        condition.withLock { _state == .complete ? 1 : min(0.99, Double(_received) / Double(max(1, _expected ?? song.estimatedSize(of: rendition)))) }
    }

    func expect(_ bytes: Int?) { condition.withLock { _expected = bytes; condition.broadcast() } }

    func append(_ data: Data) throws {
        try handle.write(contentsOf: data)
        condition.withLock { _received += data.count; condition.broadcast() }
    }

    func end(_ state: State) {
        condition.withLock {
            guard _state == .arriving else { return }
            _state = state
            if state == .complete { _expected = _received }
            condition.broadcast()
        }
    }

    /// Waits until all the bytes are there and copies them. Returns fewer only at the end of the file.
    public func read(at offset: Int, count: Int, into p: UnsafeMutableRawPointer, ticket: Ticket) throws -> Int {
        condition.lock()
        ticket.file = self
        while !ticket.isCancelled, _state == .arriving, _received < min(offset + count, _expected ?? .max) { condition.wait() }
        let cancelled = ticket.isCancelled, state = _state, available = _received
        condition.unlock()
        if cancelled { throw ReadError.cancelled }
        let n = max(0, min(count, available - offset))
        // A broken file still gives what it has.
        if n < count, case .failed(let why) = state { throw ReadError.broken(why) }
        var done = 0
        while done < n {
            let r = pread(handle.fileDescriptor, p + done, n - done, off_t(offset + done))
            guard r > 0 else { throw ReadError.broken("The file can't be read.") }
            done += r
        }
        return n
    }

    public func cancel(_ ticket: Ticket) { condition.withLock { ticket.isCancelled = true; condition.broadcast() } }

    /// Waits until the length is known and returns it; nil means the server never said and the file is still arriving.
    public func length() -> Int? { condition.withLock { _expected } }
}
