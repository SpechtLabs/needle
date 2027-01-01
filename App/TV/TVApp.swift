import AppCore
import MockServer
import OpenSubsonic
import SwiftUI

/// needle on Apple TV. The player is the app; what's next lies below it and the playlists above.
@main struct TVApp: App {
    @State private var stage = TVStage()
    @Environment(\.scenePhase) private var phase

    var body: some Scene {
        WindowGroup { TVRoot(stage: stage) }
            .onChange(of: phase, initial: true) { _, new in
                stage.pause = new == .active ? .seconds(30) : nil
                if new == .background { run { await stage.save() } }
            }
    }
}

/// Which library is on. On an Apple TV every file may be deleted while needle isn't running, so the little that has to
/// stay is kept a second time where the system leaves it alone.
@Observable final class TVStage {
    private(set) var model: AppModel? { didSet { model?.watch(every: pause); shelf?.stop(); shelf = model.map(ShelfFeed.init) } }
    @ObservationIgnored private var shelf: ShelfFeed?
    /// Where a press on the Home Screen leads.
    struct Visit: Equatable { var spot: Spot, list: String? = nil, at = UUID() }
    private(set) var visit: Visit?
    @ObservationIgnored var pause: Duration? { didSet { if pause != oldValue { model?.watch(every: pause) } } }
    private(set) var problem: String?
    private(set) var isDemo = false
    @ObservationIgnored private var mock: MockNavidrome?
    @ObservationIgnored private var folder: URL?

    /// The server without its password, which is in the keychain, the queue with the place in it, and what isn't saved yet.
    private static let precious = ["settings.json", "session.json", "drafts.json"]
    /// The system promises 500 KB in all.
    private static let most = 200_000

    func start() async {
        guard model == nil else { return }
        if UserDefaults.standard.bool(forKey: "demo") { return await demo() }
        do {
            let f = try FileManager.default.url(for: .cachesDirectory, in: .userDomainMask, appropriateFor: nil, create: true).appending(path: "needle")
            try FileManager.default.createDirectory(at: f, withIntermediateDirectories: true)
            for name in Self.precious where !FileManager.default.fileExists(atPath: f.appending(path: name).path) {
                try? UserDefaults.standard.data(forKey: name)?.write(to: f.appending(path: name))
            }
            let m = try AppModel(folder: f, access: .personal)
            m.change { $0.cacheLimit = min($0.cacheLimit, 4 << 30); $0.loadsRecent = false }
            folder = f; model = m; await m.start()
        } catch { problem = "needle can't write to its folder: \(error.localizedDescription)" }
    }

    /// The buttons under the pictures on the Home Screen. needle may only just be starting, so the library comes first.
    func open(_ u: URL) async {
        guard u.scheme == "needle" else { return }
        for _ in 0..<100 where model == nil || model!.catalogue.isEmpty { try? await Task.sleep(for: .milliseconds(100)) }
        guard let model, !model.catalogue.isEmpty else { return }
        let id = URLComponents(url: u, resolvingAgainstBaseURL: false)?.queryItems?.first { $0.name == "id" }?.value
        switch u.host() {
        case "play":
            if let id {
                if id == "favorites" { await model.play(QueueSource(.songs, id: id, title: "Favorites"), model.lovedSongs) }
                else if let p = model.list(id) { await model.play(QueueSource(.playlist, id: p.id, title: p.name), model.songs(p)) }
            } else if !model.isPlaying { await model.toggle() }
            visit = Visit(spot: .player)
        case "player": visit = Visit(spot: .player)
        case "list": visit = Visit(spot: .lists, list: id)
        default: break
        }
    }

    func save() async {
        guard let model else { return }
        await model.flush()
        guard let folder else { return }
        for name in Self.precious { if let d = try? Data(contentsOf: folder.appending(path: name)), d.count <= Self.most { UserDefaults.standard.set(d, forKey: name) } }
    }

    /// Invented music from a server inside the app.
    func demo() async {
        model?.stop()
        do {
            let server = MockNavidrome(signIn: .proxy), f = DemoFolder.fresh()
            server.setLive(true)
            let how = UserDefaults.standard.string(forKey: "model")
            server.setModel(how != "off", wait: how == "slow" ? 5 : 1, pause: how == "slow" ? 0.6 : 0.15)
            let m = try AppModel(folder: f, network: NetworkWatch(monitored: false), secrets: Forgetful(), access: .personal)
            m.change { $0.loadsRecent = false }
            await m.start()
            var address = try await server.start()
            #if targetEnvironment(simulator)
            // A server on this Mac that other devices use as well: `-server http://127.0.0.1:…`.
            if let a = UserDefaults.standard.string(forKey: "server"), let u = URL(string: a), u.host() == "127.0.0.1" { address = u }
            #endif
            problem = await m.use(Server(address: address), secret: nil)
            folder = nil; mock = server; isDemo = true
            if UserDefaults.standard.string(forKey: "situation") != "first" { await Self.fill(m) }
            if UserDefaults.standard.string(forKey: "situation") == "shared" {
                server.setSharing(with: ["Ben", "Anna"])
                let all = m.catalogue.albums.flatMap { a in a.songs.enumerated().filter { $0.offset % 4 == 2 }.map(\.element.id) }
                let id = server.share("Kitchen, Loud", from: "Ben", songs: Array(all.prefix(9)))
                server.add(Array(all.dropFirst(9).prefix(2)), to: id, as: "Ben")
                await m.refresh(force: true)
            }
            model = m
        } catch { problem = error.localizedDescription }
    }

    private static func fill(_ m: AppModel) async {
        func song(_ t: String) -> Song? { m.catalogue.songs(matching: t).first { $0.title == t } }
        func list(_ name: String, _ songs: [Song]) -> SavedPlaylist {
            guard let p = m.playlists.first(where: { $0.name == name && !$0.isReadOnly }) else { return m.makePlaylist(name, songs) }
            m.changePlaylist(p.id, nil) { $0.songIDs = songs.map(\.id) }
            return m.playlists.first { $0.id == p.id } ?? p
        }
        _ = list("Sunday Morning, Slowly", ["Dimanche", "The Milking Bell", "Sem pressa", "Blue Hour", "Low Sun", "the slow one"].compactMap(song))
        let coast = m.catalogue.albums.flatMap { a in a.songs.enumerated().filter { $0.offset % 5 == 1 }.map(\.element) }
        let drive = list("Drive to the Coast", coast)
        await m.play(QueueSource(.playlist, id: drive.id, title: drive.name), coast, at: coast.firstIndex { $0.title == "Salt Year" } ?? 0)
        await m.pause(); await m.seek(to: 72)
        await m.addToQueue(["赤いポスト", "Canal Lights"].compactMap(song))
    }
    private struct Forgetful: SecretStore { func secret(for: Server) -> String? { nil }; func set(_: String?, for: Server) {} }
}

struct TVRoot: View {
    var stage: TVStage
    var body: some View {
        Group {
            if let model = stage.model {
                Group {
                    if !stage.isDemo, model.settings.server == nil || model.isLockedOut { SignIn(demo: { run { await stage.demo() } }) }
                    else if model.catalogue.isEmpty { Reading() }
                    else { Home(visit: stage.visit) }
                }
                .environment(model)
            } else if let p = stage.problem { ContentUnavailableView("needle can't start", systemImage: "exclamationmark.triangle", description: Text(p)) } else { Color.page }
        }
        .preferredColorScheme(UserDefaults.standard.string(forKey: "theme").map { $0 == "light" ? .light : .dark })
        .task { await stage.start() }
        .onOpenURL { u in run { await stage.open(u) } }
    }
}

/// While the library is read for the first time.
private struct Reading: View {
    @Environment(AppModel.self) private var model
    var body: some View {
        VStack(alignment: .leading, spacing: 24) {
            Text("Reading your library").headline(104)
            if let p = model.progress {
                Text("\(p.done) of \(p.of) albums").foregroundStyle(.secondary).monospacedDigit()
                ProgressView(value: Double(p.done), total: Double(max(1, p.of))).tint(.primary).frame(width: 700)
            } else if case .unreachable(let why) = model.connection { Text(why).foregroundStyle(.secondary) }
            else if case .refused(let why) = model.connection { Text(why).foregroundStyle(.secondary) }
            else { ProgressView() }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .leading).padding(.leading, 70).background(Color.page)
    }
}

extension AppModel {
    func album(of s: Song) -> Album? { catalogue.album(ofSong: s.id) }
}
