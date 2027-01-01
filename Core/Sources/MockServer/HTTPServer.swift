import Foundation
import Network

public struct HTTPRequest: Sendable {
    public let method: String
    public let path: String
    public let query: [String: String]
    /// Every value per name, in order; OpenSubsonic repeats names such as `id`.
    public let items: [URLQueryItem]
    /// Names in lower case.
    public let headers: [String: String]
    public let body: Data
}

public struct HTTPResponse: Sendable {
    public var status = 200
    public var type = "application/octet-stream"
    public var headers: [String: String] = [:]
    public var body = Data()
    /// Answer `Range` with 206. A server that transcodes on the fly can't.
    public var ranges = true
    /// Leave `Content-Length` out and send the body in chunks, as a transcoding server does.
    public var unknownLength = false
    /// Bytes per second; nil sends as fast as the reader takes it.
    public var bytesPerSecond: Int?
    /// Wait before the first byte.
    public var delay: Duration = .zero
    /// Break the connection after this many bytes of the body.
    public var cutAfter: Int?
    /// Comes piece by piece and stays open until this ends or the reader leaves.
    var stream: AsyncStream<Data>?
    var onClose: (@Sendable () -> Void)?

    public init(status: Int = 200, type: String = "application/octet-stream", body: Data = Data()) {
        self.status = status; self.type = type; self.body = body
    }
}

/// A small HTTP/1.1 server on the loopback address, for tests, demos and measurements. It isn't meant for a network.
public final class HTTPServer: Sendable {
    public typealias Handler = @Sendable (HTTPRequest) async -> HTTPResponse

    public struct LogEntry: Sendable { public let request: HTTPRequest; public let range: String?; public let sent: Int }

    private struct State { var log: [LogEntry] = []; var connections: [ObjectIdentifier: NWConnection] = [:]; var reachable = true }

    private let listener: NWListener
    private let queue = DispatchQueue(label: "needle.mock-server")
    private let handler: Handler
    private let state = Mutexed(State())

    public init(handler: @escaping Handler) throws {
        self.handler = handler
        let p = NWParameters.tcp
        p.requiredLocalEndpoint = .hostPort(host: .ipv4(.loopback), port: .any)
        listener = try NWListener(using: p)
    }

    /// Starts listening and returns the address.
    public func start() async throws -> URL {
        listener.newConnectionHandler = { [weak self] c in self?.accept(c) }
        let once = Mutexed(false)
        try await withCheckedThrowingContinuation { (k: CheckedContinuation<Void, Error>) in
            listener.stateUpdateHandler = { s in
                let result: Result<Void, Error>
                switch s {
                case .ready: result = .success(())
                case .failed(let e): result = .failure(e)
                default: return
                }
                if once.with({ let was = $0; $0 = true; return !was }) { k.resume(with: result) }
            }
            listener.start(queue: queue)
        }
        return URL(string: "http://127.0.0.1:\(listener.port!.rawValue)")!
    }

    public func stop() { listener.cancel(); dropConnections() }

    /// False refuses new connections and breaks the open ones, like a tunnel on a train.
    public func setReachable(_ yes: Bool) {
        state.with { $0.reachable = yes }
        if !yes { dropConnections() }
    }

    public var log: [LogEntry] { state.with { $0.log } }
    public func clearLog() { state.with { $0.log = [] } }

    private func dropConnections() {
        for c in state.with({ let all = Array($0.connections.values); $0.connections = [:]; return all }) { c.forceCancel() }
    }

    private func accept(_ c: NWConnection) {
        let ok = state.with { s -> Bool in
            if s.reachable { s.connections[ObjectIdentifier(c)] = c }
            return s.reachable
        }
        guard ok else { c.forceCancel(); return }
        c.start(queue: queue)
        Task {
            var buffer = Data()
            while let request = await Self.read(from: c, buffer: &buffer) {
                let response = await handler(request)
                guard await send(response, to: request, over: c) else { break }
            }
            c.cancel()
            _ = state.with { $0.connections.removeValue(forKey: ObjectIdentifier(c)) }
        }
    }

    private static func receive(_ c: NWConnection) async -> Data? {
        await withCheckedContinuation { k in
            c.receive(minimumIncompleteLength: 1, maximumLength: 1 << 16) { data, _, done, error in
                k.resume(returning: (data?.isEmpty ?? true) || error != nil ? nil : data)
            }
        }
    }

    private static func read(from c: NWConnection, buffer: inout Data) async -> HTTPRequest? {
        let end = Data("\r\n\r\n".utf8)
        while buffer.range(of: end) == nil {
            guard let more = await receive(c), buffer.count < 1 << 20 else { return nil }
            buffer.append(more)
        }
        let split = buffer.range(of: end)!
        let lines = String(decoding: buffer[..<split.lowerBound], as: UTF8.self).components(separatedBy: "\r\n")
        let first = lines[0].split(separator: " ")
        guard first.count >= 2 else { return nil }
        var headers: [String: String] = [:]
        for l in lines.dropFirst() {
            guard let colon = l.firstIndex(of: ":") else { continue }
            headers[l[..<colon].lowercased()] = l[l.index(after: colon)...].trimmingCharacters(in: .whitespaces)
        }
        buffer.removeSubrange(..<split.upperBound)
        let length = Int(headers["content-length"] ?? "") ?? 0
        while buffer.count < length {
            guard let more = await receive(c) else { return nil }
            buffer.append(more)
        }
        let body = Data(buffer.prefix(length))
        buffer.removeFirst(length)
        buffer = Data(buffer)
        var parts = URLComponents(string: String(first[1])) ?? URLComponents()
        var items = parts.queryItems ?? []
        if headers["content-type"]?.hasPrefix("application/x-www-form-urlencoded") == true {
            parts.percentEncodedQuery = String(decoding: body, as: UTF8.self).replacingOccurrences(of: "+", with: "%20")
            items += parts.queryItems ?? []
        }
        return HTTPRequest(method: String(first[0]), path: parts.path, query: Dictionary(items.map { ($0.name, $0.value ?? "") }) { a, _ in a },
                           items: items, headers: headers, body: body)
    }

    private func write(_ data: Data, to c: NWConnection) async -> Bool {
        await withCheckedContinuation { k in c.send(content: data, completion: .contentProcessed { k.resume(returning: $0 == nil) }) }
    }

    /// Returns whether the connection can carry another request.
    private func send(_ r: HTTPResponse, to q: HTTPRequest, over c: NWConnection) async -> Bool {
        if r.delay > .zero { try? await Task.sleep(for: r.delay) }
        if let stream = r.stream {
            // Nothing more is expected from the reader, so anything that comes is the end.
            let leaving = Task { _ = await Self.receive(c); r.onClose?() }
            var isThere = await write(Data("HTTP/1.1 200 OK\r\nContent-Type: \(r.type)\r\nConnection: close\r\n\r\n".utf8), to: c)
            for await piece in stream where isThere { isThere = await write(piece, to: c) }
            leaving.cancel()
            return false
        }
        var status = r.status, headers = r.headers, slice = 0..<r.body.count
        headers["Content-Type"] = r.type
        if r.ranges {
            headers["Accept-Ranges"] = "bytes"
            if status == 200, let wanted = q.headers["range"], let range = Self.parse(wanted, size: r.body.count) {
                if range.isEmpty { status = 416; slice = 0..<0; headers["Content-Range"] = "bytes */\(r.body.count)" } else {
                    status = 206; slice = range
                    headers["Content-Range"] = "bytes \(range.lowerBound)-\(range.upperBound - 1)/\(r.body.count)"
                }
            }
        }
        if r.unknownLength { headers["Transfer-Encoding"] = "chunked" } else { headers["Content-Length"] = String(slice.count) }
        let head = "HTTP/1.1 \(status) \(HTTPURLResponse.localizedString(forStatusCode: status))\r\n"
            + headers.map { "\($0): \($1)\r\n" }.sorted().joined() + "\r\n"
        var sent = 0, alive = await write(Data(head.utf8), to: c)
        let base = r.body.startIndex, chunk = r.bytesPerSecond.map { max(1, min(1 << 16, $0 / 20)) } ?? 1 << 16
        let clock = ContinuousClock(), begin = clock.now
        if q.method != "HEAD" {
            while alive, sent < slice.count {
                var n = min(chunk, slice.count - sent)
                if let cut = r.cutAfter { n = min(n, cut - sent) }
                if n <= 0 { c.forceCancel(); alive = false; break }
                let from = base + slice.lowerBound + sent
                let piece = r.body[from..<from + n]
                alive = await write(r.unknownLength ? Data("\(String(n, radix: 16))\r\n".utf8) + piece + Data("\r\n".utf8) : piece, to: c)
                if alive { sent += n }
                if let rate = r.bytesPerSecond { try? await clock.sleep(until: begin + .seconds(Double(sent) / Double(rate))) }
            }
        }
        let total = sent
        state.with { $0.log.append(LogEntry(request: q, range: q.headers["range"], sent: total)) }
        if r.unknownLength, alive, q.method != "HEAD" { alive = await write(Data("0\r\n\r\n".utf8), to: c) }
        return alive
    }

    static func parse(_ header: String, size: Int) -> Range<Int>? {
        guard header.hasPrefix("bytes="), !header.contains(",") else { return nil }
        let p = header.dropFirst(6).split(separator: "-", maxSplits: 1, omittingEmptySubsequences: false)
        guard p.count == 2 else { return nil }
        if p[0].isEmpty { guard let n = Int(p[1]) else { return nil }; return max(0, size - n)..<size }
        guard let from = Int(p[0]) else { return nil }
        guard from < size else { return 0..<0 }
        return from..<min(size, (Int(p[1]) ?? size - 1) + 1)
    }
}

/// A value behind a lock.
final class Mutexed<Value>: @unchecked Sendable {
    private let lock = NSLock()
    private var value: Value
    init(_ value: Value) { self.value = value }
    func with<R>(_ body: (inout Value) throws -> R) rethrows -> R { try lock.withLock { try body(&value) } }
}
