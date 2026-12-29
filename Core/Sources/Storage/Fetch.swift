import Foundation

/// Where a song comes from. The app builds the requests, so storage doesn't know the server's API.
public protocol SongSource: Sendable {
    func request(for song: SongRef, as rendition: Rendition) -> URLRequest
}

/// Measured speed of the connection, in bytes per second. Recent songs count more.
public final class Throughput: @unchecked Sendable {
    private let lock = NSLock()
    private var value: Double?
    public init() {}
    public var bytesPerSecond: Double? { lock.withLock { value } }
    /// Small pieces measure the delay and not the speed, so they're left out.
    public func add(bytes: Int, seconds: Double) {
        guard bytes > 200_000, seconds > 0 else { return }
        let new = Double(bytes) / seconds
        lock.withLock { value = value.map { $0 * 0.6 + new * 0.4 } ?? new }
    }
    /// After a change of network the old number says nothing.
    public func forget() { lock.withLock { value = nil } }
}

/// Brings one song into its file. A broken connection is resumed where it stopped; the reader only notices a wait.
final class Fetch: Sendable {
    enum Failure: Error, Equatable {
        /// The server answered, and the answer isn't the song.
        case refused(Int)
        /// The connection broke and this copy can't be continued: the server makes it on the fly.
        case notResumable
        case disk(String)
        case cancelled
    }

    let file: SongFile
    let session: URLSession
    let request: URLRequest
    let throughput: Throughput
    /// Called when a wait begins or ends, for the interface.
    let onWaiting: @Sendable (Bool) -> Void

    init(file: SongFile, request: URLRequest, session: URLSession, throughput: Throughput, onWaiting: @escaping @Sendable (Bool) -> Void = { _ in }) {
        self.file = file; self.request = request; self.session = session; self.throughput = throughput; self.onWaiting = onWaiting
    }

    /// `validator` is the server's mark for this version of the file, from an earlier attempt.
    func run(validator: String?, onValidator: @escaping @Sendable (String?) -> Void) async throws(Failure) {
        var validator = validator, failures = 0, resumable = file.rendition.isOriginal
        while true {
            if Task.isCancelled { throw .cancelled }
            let before = file.received
            do {
                try await attempt(validator: &validator, resumable: &resumable, onValidator: onValidator)
                return
            } catch let f as Failure { throw f } catch {
                if Task.isCancelled || (error as? URLError)?.code == .cancelled { throw .cancelled }
                if file.received > before { failures = 0 }
                guard resumable || file.received == 0 else { throw .notResumable }
                failures += 1
                onWaiting(true)
                try? await Task.sleep(for: .milliseconds(min(8_000, 250 << min(failures, 6))))
            }
        }
    }

    private func attempt(validator: inout String?, resumable: inout Bool, onValidator: @Sendable (String?) -> Void) async throws {
        var r = request
        let from = file.received
        r.timeoutInterval = 15
        if from > 0 {
            r.setValue("bytes=\(from)-", forHTTPHeaderField: "Range")
            if let validator { r.setValue(validator, forHTTPHeaderField: "If-Range") }
        }
        let (response, chunks) = try await session.chunks(for: r)
        guard let http = response as? HTTPURLResponse else { throw Failure.refused(0) }
        if http.statusCode == 416, let size = http.value(forHTTPHeaderField: "Content-Range")?.split(separator: "/").last.flatMap({ Int($0) }), size == from { return }
        // 502 to 504 come from something in front of the server and pass.
        if (502...504).contains(http.statusCode) { throw URLError(.cannotConnectToHost) }
        guard http.statusCode == (from > 0 ? 206 : 200) else {
            // 200 to a range means the song changed or can't be continued.
            throw http.statusCode == 200 ? Failure.notResumable : Failure.refused(http.statusCode)
        }
        // Subsonic reports errors as a document with status 200.
        if let type = http.mimeType, type.hasPrefix("text/") || type.hasSuffix("json") || type.hasSuffix("xml") { throw Failure.refused(200) }
        let length = http.expectedContentLength
        if length > 0 { file.expect(from + Int(length)) }
        resumable = http.value(forHTTPHeaderField: "Accept-Ranges") == "bytes" || http.statusCode == 206
        validator = http.value(forHTTPHeaderField: "ETag") ?? http.value(forHTTPHeaderField: "Last-Modified")
        if resumable { onValidator(validator) }
        onWaiting(false)
        let clock = ContinuousClock(), begin = clock.now
        var got = 0
        for try await chunk in chunks {
            do { try file.append(chunk) } catch { throw Failure.disk(error.localizedDescription) }
            got += chunk.count
        }
        if length > 0, got < length { throw URLError(.networkConnectionLost) }
        let t = (clock.now - begin).components
        throughput.add(bytes: got, seconds: Double(t.seconds) + Double(t.attoseconds) / 1e18)
    }
}

extension URLSession {
    /// The body in the pieces in which it arrives. `bytes(for:)` hands over single bytes, which costs too much at 100 MB/s.
    func chunks(for request: URLRequest) async throws -> (URLResponse, AsyncThrowingStream<Data, Error>) {
        let d = ChunkDelegate(), task = dataTask(with: request)
        task.delegate = d
        let (stream, out) = AsyncThrowingStream<Data, Error>.makeStream()
        out.onTermination = { _ in task.cancel() }
        d.out = out
        let response = try await withTaskCancellationHandler {
            try await withCheckedThrowingContinuation { k in d.head = k; task.resume() }
        } onCancel: { task.cancel() }
        return (response, stream)
    }
}

private final class ChunkDelegate: NSObject, URLSessionDataDelegate, @unchecked Sendable {
    // Set before the task starts, afterwards only touched on the session's queue.
    var head: CheckedContinuation<URLResponse, Error>?
    var out: AsyncThrowingStream<Data, Error>.Continuation?

    func urlSession(_ s: URLSession, dataTask: URLSessionDataTask, didReceive r: URLResponse) async -> URLSession.ResponseDisposition {
        head?.resume(returning: r); head = nil
        return .allow
    }
    func urlSession(_ s: URLSession, dataTask: URLSessionDataTask, didReceive data: Data) { out?.yield(data) }
    func urlSession(_ s: URLSession, task: URLSessionTask, didCompleteWithError error: Error?) {
        head?.resume(throwing: error ?? URLError(.badServerResponse)); head = nil
        out?.finish(throwing: error)
    }
}
