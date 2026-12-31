import Foundation

/// Where a demo keeps its music while it runs. The system only empties the temporary folder now and then, and a demo leaves some
/// 300 MB, so a new one clears away those before it.
public enum DemoFolder {
    public static func fresh(in tmp: URL = FileManager.default.temporaryDirectory, now: Date = .now) -> URL {
        #if os(macOS)
        // Another needle may be showing a demo right now.
        let age: TimeInterval = 86400
        #else
        let age: TimeInterval = 0
        #endif
        clear(in: tmp, before: now - age)
        return tmp.appending(path: "needle-demo-\(UUID().uuidString)")
    }
    static func clear(in tmp: URL, before: Date) {
        let all = (try? FileManager.default.contentsOfDirectory(at: tmp, includingPropertiesForKeys: [.contentModificationDateKey])) ?? []
        for f in all where f.lastPathComponent.hasPrefix("needle-demo-") {
            if let d = try? f.resourceValues(forKeys: [.contentModificationDateKey]).contentModificationDate, d <= before { try? FileManager.default.removeItem(at: f) }
        }
    }
}
