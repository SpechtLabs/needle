import Foundation

/// Brings kept songs with the system's own transfers. They go on while needle is suspended, and also after the system
/// ended it; the next start picks up what has arrived. Songs that play don't come this way, they're read while they arrive.
final class Courier: NSObject, URLSessionDownloadDelegate, @unchecked Sendable {
    struct Parcel: Codable, Hashable, Sendable { var song: SongRef; var rendition: Rendition }
    enum News: Sendable { case progress(Parcel, Double), arrived(Parcel, URL), failed(Parcel) }

    private let lock = NSLock(), folder: URL, tell: @Sendable (News) -> Void
    private var session: URLSession!, onIdle: [CheckedContinuation<Void, Never>] = [], isIdle = false
    /// Parcels whose answer wasn't a song, so their end counts as a failure.
    private var spoiled: Set<Int> = []

    /// `folder` takes what arrived until the store has it. Whatever a crash left in there is fetched again.
    init(configuration c: URLSessionConfiguration, folder: URL, tell: @escaping @Sendable (News) -> Void) throws {
        self.folder = folder; self.tell = tell
        super.init()
        try? FileManager.default.removeItem(at: folder)
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        c.urlCache = nil; c.requestCachePolicy = .reloadIgnoringLocalCacheData; c.httpMaximumConnectionsPerHost = 2
        // Kept music waits for a network that costs nothing.
        c.allowsExpensiveNetworkAccess = false; c.allowsConstrainedNetworkAccess = false
        session = URLSession(configuration: c, delegate: self, delegateQueue: nil)
    }

    /// Everything that should be on its way. Transfers that already run go on, others end.
    func bring(_ all: [(parcel: Parcel, request: URLRequest)]) async {
        var missing = Dictionary(all.map { ($0.parcel, $0.request) }) { a, _ in a }
        for t in await session.allTasks {
            guard t.state == .running || t.state == .suspended else { continue }
            if let p = Self.parcel(t), missing.removeValue(forKey: p) != nil { continue }
            t.cancel()
        }
        for (p, r) in all.map({ ($0.parcel, $0.request) }) where missing.removeValue(forKey: p) != nil {
            let t = session.downloadTask(with: r)
            t.taskDescription = (try? JSONEncoder().encode(p)).map { String(decoding: $0, as: UTF8.self) }
            t.countOfBytesClientExpectsToReceive = Int64(p.song.estimatedSize(of: p.rendition))
            t.resume()
        }
    }

    func drop(_ songID: String) async { for t in await session.allTasks where Self.parcel(t)?.song.id == songID { t.cancel() } }

    /// Returns once the system has told everything it had to tell. For a start in the background.
    func settled() async {
        await withCheckedContinuation { k in
            let now = lock.withLock { let was = isIdle; if was { isIdle = false } else { onIdle.append(k) }; return was }
            if now { k.resume() }
        }
    }

    func end() { session.finishTasksAndInvalidate() }

    private static func parcel(_ t: URLSessionTask) -> Parcel? { t.taskDescription.flatMap { try? JSONDecoder().decode(Parcel.self, from: Data($0.utf8)) } }

    // MARK: What the system says

    func urlSession(_: URLSession, downloadTask t: URLSessionDownloadTask, didWriteData _: Int64, totalBytesWritten n: Int64, totalBytesExpectedToWrite all: Int64) {
        guard let p = Self.parcel(t) else { return }
        tell(.progress(p, min(0.99, Double(n) / Double(max(1, all > 0 ? Int(all) : p.song.estimatedSize(of: p.rendition))))))
    }

    func urlSession(_: URLSession, downloadTask t: URLSessionDownloadTask, didFinishDownloadingTo here: URL) {
        guard let p = Self.parcel(t) else { return }
        // Subsonic reports errors as a document with status 200.
        let http = t.response as? HTTPURLResponse, type = http?.mimeType ?? "", isSong = [200, 206].contains(http?.statusCode ?? 0) && !(type.hasPrefix("text/") || type.hasSuffix("json") || type.hasSuffix("xml"))
        let to = folder.appending(path: UUID().uuidString)
        // The system deletes its file as soon as this returns.
        guard isSong, (try? FileManager.default.moveItem(at: here, to: to)) != nil else { lock.withLock { _ = spoiled.insert(t.taskIdentifier) }; return }
        tell(.arrived(p, to))
    }

    func urlSession(_ s: URLSession, task t: URLSessionTask, didCompleteWithError error: (any Error)?) {
        guard let p = Self.parcel(t) else { return }
        if let e = error as NSError? {
            // Somebody swiped needle away. The system hands back what it had, and the song goes on from there.
            if e.userInfo[NSURLErrorBackgroundTaskCancelledReasonKey] != nil, let had = e.userInfo[NSURLSessionDownloadTaskResumeData] as? Data {
                let again = s.downloadTask(withResumeData: had); again.taskDescription = t.taskDescription; again.resume(); return
            }
            tell(.failed(p))
        } else if lock.withLock({ spoiled.remove(t.taskIdentifier) }) != nil { tell(.failed(p)) }
    }

    func urlSessionDidFinishEvents(forBackgroundURLSession _: URLSession) {
        let waiting = lock.withLock { isIdle = onIdle.isEmpty; defer { onIdle = [] }; return onIdle }
        for k in waiting { k.resume() }
    }
}
