import AppCore
import MockServer
import SwiftUI

@main struct NeedleApp: App {
    @State private var stage = Stage()
    @Environment(\.scenePhase) private var phase

    var body: some Scene {
        #if os(macOS)
        // One player, so one main window.
        Window("needle", id: "main") { Root(stage: stage).frame(minWidth: 760, minHeight: 480) }
            .defaultSize(width: 1360, height: 860).windowStyle(.hiddenTitleBar).commands { MusicCommands(stage: stage) }
            .onChange(of: phase, initial: true) { _, new in stage.pause = new == .active ? .seconds(30) : .seconds(300); if new != .active { flush() } }
        SwiftUI.Settings { if let model = stage.model { SettingsPage().environment(model).frame(width: 520, height: 560) } }
        #else
        WindowGroup { Root(stage: stage) }.commands { MusicCommands(stage: stage) }
            .onChange(of: phase, initial: true) { _, new in
                if new != .inactive { stage.pause = new == .active ? .seconds(30) : nil }
                if new != .active { flush() }
            }
            // Songs arrived while needle wasn't running.
            .backgroundTask(.urlSession(Stage.transfersID)) { await stage.collect() }
        #endif
    }
    private func flush() { if let m = stage.model { run { await m.flush() } } }
}

/// Which library is on: the real one, or the demo with invented music from a server inside the app.
@Observable final class Stage {
    private(set) var model: AppModel? { didSet { model?.watch(every: pause) } }
    /// How long needle waits before it asks the server again for changes from other devices.
    @ObservationIgnored var pause: Duration? { didSet { if pause != oldValue { model?.watch(every: pause) } } }
    private(set) var problem: String?
    private(set) var isDemo = false
    let place = Place()
    @ObservationIgnored private var mock: MockNavidrome?
    @ObservationIgnored private var feed: WidgetFeed?

    init() {
        // A widget can start needle in the background, where no window asks for the model.
        Remote.act = { [weak self] wish in
            guard let self else { return }
            Task { await self.start() }
            for _ in 0..<200 where self.model?.isRestored != true { try? await Task.sleep(for: .milliseconds(50)) }
            await self.feed?.act(wish)
        }
    }

    nonisolated static let transfersID = "de.specht-labs.needle.songs"
    /// On the Mac needle keeps running, so it fetches for itself.
    private static var transfers: URLSessionConfiguration? {
        #if os(iOS)
        let c = URLSessionConfiguration.background(withIdentifier: transfersID)
        c.sessionSendsLaunchEvents = true; c.isDiscretionary = false
        return c
        #else
        nil
        #endif
    }
    func collect() async {
        Task { await start() }
        for _ in 0..<200 where model?.isRestored != true { try? await Task.sleep(for: .milliseconds(50)) }
        await model?.collectArrivals()
    }

    /// From a widget: the player, or a playlist by its id.
    func open(_ u: URL) {
        guard u.scheme == "needle", let model else { return }
        if u.host() == "player" { place.open(.nowPlaying); return }
        let id = URLComponents(url: u, resolvingAgainstBaseURL: false)?.queryItems?.first { $0.name == "id" }?.value
        if u.host() == "playlist", let id, model.playlists.contains(where: { $0.id == id }) { place.open(.playlist(id)) }
    }

    /// The demo's invented songs stay out of real widgets; only the simulator shows them.
    private func feedWidgets(_ m: AppModel) {
        #if !targetEnvironment(simulator)
        if isDemo, !UserDefaults.standard.bool(forKey: "feed") { feed = nil; return }
        #endif
        let f = WidgetFeed(m); feed = f; run { await f.write() }
    }

    func start() async {
        guard model == nil else { return }
        if UserDefaults.standard.bool(forKey: "demo") { return await demo() }
        do {
            let folder = try FileManager.default.url(for: .applicationSupportDirectory, in: .userDomainMask, appropriateFor: nil, create: true).appending(path: "needle")
            // Playlists somebody makes here go to the server. Everything else there stays as it is.
            let m = try AppModel(folder: folder, access: .personal, transfers: Self.transfers)
            place.model = m; model = m; feedWidgets(m); await m.start()
            place.begin(.home)
        } catch { problem = "needle can't write to its folder: \(error.localizedDescription)" }
    }

    /// The demo keeps to a folder of its own that's thrown away, so it can't touch anything real.
    func demo() async {
        model?.stop()
        #if targetEnvironment(simulator)
        if let a = UserDefaults.standard.string(forKey: "server"), let u = URL(string: a), u.host() == "127.0.0.1" { return await away(u) }
        #endif
        do {
            let server = MockNavidrome(signIn: .proxy), folder = DemoFolder.fresh()
            server.setLive(true); server.setModel(true, wait: 1.5, pause: 0.1)
            let m = try AppModel(folder: folder, network: NetworkWatch(monitored: false), secrets: Forgetful(), system: !Staging.isOn, access: .personal)
            place.model = m; mock = server; isDemo = true; model = m; feedWidgets(m)
            await m.start()
            problem = await m.use(Server(address: try await server.start()), secret: nil)
            place.begin(.home)
            await Staging.prepare(m, place, server)
        } catch { problem = error.localizedDescription }
    }
    #if targetEnvironment(simulator)
    /// A demo whose server is another process and whose folder stays, to see what happens when the app is killed: `-server http://127.0.0.1:…`.
    private func away(_ u: URL) async {
        do {
            let folder = FileManager.default.temporaryDirectory.appending(path: "needle-away-\(u.port ?? 0)")
            let m = try AppModel(folder: folder, network: NetworkWatch(monitored: false), secrets: Forgetful(), access: .personal, transfers: Self.transfers)
            place.model = m; isDemo = true; model = m; await m.start()
            m.change { $0.loadsRecent = false }
            if m.settings.server == nil { problem = await m.use(Server(address: u), secret: nil) }
            if let p = m.playlists.first(where: { $0.name == "For the Train" }) { return place.begin(.playlist(p.id)) }
            let p = m.makePlaylist("For the Train", Array(m.catalogue.albums.flatMap(\.songs).prefix(8)))
            place.begin(.playlist(p.id)); await m.keep(QueueSource(.playlist, id: p.id, title: p.name))
        } catch { problem = error.localizedDescription }
    }
    #endif
    private struct Forgetful: SecretStore { func secret(for: Server) -> String? { nil }; func set(_: String?, for: Server) {} }
}

struct Root: View {
    var stage: Stage
    var body: some View {
        Group {
            if let model = stage.model {
                Group {
                    if model.settings.server == nil, !stage.isDemo { Connect(demo: { run { await stage.demo() } }) }
                    else if model.catalogue.isEmpty { ReadingNote() }
                    else { Shell() }
                }
                .environment(model).environment(stage.place)
                #if os(iOS)
                .background { Finishing(composer: model.composer) }
                #endif
                .onChange(of: model.notice) { _, n in if let n { stage.place.say(n.text) } }
            } else if let p = stage.problem { ContentUnavailableView("needle can't start", systemImage: "exclamationmark.triangle", description: Text(p)) } else { Color.clear }
        }
        .modifier(Staging.Look())
        .task { await stage.start() }
        .onOpenURL { stage.open($0) }
    }
}

#if os(iOS)
/// A playlist that's being written goes on for a while when somebody leaves the app. iOS gives it about half a minute.
private struct Finishing: View {
    var composer: Composer
    @State private var task = UIBackgroundTaskIdentifier.invalid
    var body: some View {
        Color.clear.onChange(of: composer.isBusy) { _, busy in
            if busy, task == .invalid { task = UIApplication.shared.beginBackgroundTask(withName: "Playlist") { end() } } else if !busy { end() }
        }
    }
    private func end() { if task != .invalid { UIApplication.shared.endBackgroundTask(task); task = .invalid } }
}
#endif
