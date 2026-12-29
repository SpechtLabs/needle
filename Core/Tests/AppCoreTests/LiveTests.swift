@testable import AppCore
import Foundation
import OpenSubsonic
import Playback
import Storage
import Testing

private let live = ProcessInfo.processInfo.environment["NEEDLE_LIVE_SERVER"].flatMap(Server.address)

/// Reads from a real server when NEEDLE_LIVE_SERVER has its address. The client is read only, and two songs are
/// fetched at most. It prints numbers and never names.
@MainActor @Suite(.enabled(if: live != nil)) struct LiveTests {
    @Test func readsTheLibraryAndPlaysASong() async throws {
        let folder = FileManager.default.temporaryDirectory.appending(path: "needle-live-\(UUID().uuidString)")
        defer { try? FileManager.default.removeItem(at: folder) }
        let m = try AppModel(folder: folder, output: SilentOutput(), network: NetworkWatch(monitored: false), secrets: NoSecrets(), system: false)
        await m.start()
        m.change { $0.loadsRecent = false }
        let clock = ContinuousClock()
        let took = await clock.measure { #expect(await m.use(Server(address: live!), secret: nil) == nil) }
        print("LIVE \(m.catalogue.albums.count) albums, \(m.catalogue.songCount) songs in \(took)")
        #expect(m.client?.access == .readOnly && m.catalogue.songCount > 0)
        #expect(m.catalogue.albums.allSatisfy { $0.songs.count == $0.songCount })

        let songs = m.catalogue.albums.flatMap(\.songs), flac = try #require(songs.filter { $0.suffix == "flac" && ($0.duration ?? 0) > 60 }.min { $0.size ?? 0 < $1.size ?? 0 })
        let begun = clock.now
        await m.play(QueueSource(.songs, title: "One song"), [flac])
        #expect(await soon(15) { m.now.phase == .playing })
        print("LIVE FLAC plays after \(clock.now - begun): \(m.soundPath?.line ?? "-")")
        #expect(m.now.format?.rate == flac.samplingRate && m.now.format?.bits == flac.bitDepth)
        #expect(await soon(15) { m.here[flac.id] == .original })
        await m.clearQueue(); await m.clearCache()

        m.change { $0.quality.open = .opus128 }
        await m.play(QueueSource(.songs, title: "One song"), [flac])
        #expect(await soon(15) { m.now.phase == .playing })
        print("LIVE transcode: \(m.soundPath?.line ?? "-")")
        #expect(m.now.format?.codec == "Opus")
        m.stop()
    }
}
