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
            .onChange(of: phase) { _, new in if new != .active { flush() } }
        SwiftUI.Settings { if let model = stage.model { SettingsPage().environment(model).frame(width: 520, height: 560) } }
        #else
        WindowGroup { Root(stage: stage) }.commands { MusicCommands(stage: stage) }
            .onChange(of: phase) { _, new in if new != .active { flush() } }
        #endif
    }
    private func flush() { if let m = stage.model { run { await m.flush() } } }
}

/// Which library is on: the real one, or the demo with invented music from a server inside the app.
@Observable final class Stage {
    private(set) var model: AppModel?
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
            let m = try AppModel(folder: folder, access: .playlists)
            place.model = m; model = m; feedWidgets(m); await m.start()
            place.begin(first(m))
        } catch { problem = "needle can't write to its folder: \(error.localizedDescription)" }
    }

    /// The playlist put on last, otherwise the newest one, otherwise the search.
    private func first(_ m: AppModel) -> Page {
        let last = m.recent.first { r in r.kind == .playlist && m.playlists.contains { $0.id == r.id } }?.id
        return (last ?? m.playlists.first?.id).map(Page.playlist) ?? .search
    }

    /// The demo keeps to a folder of its own that's thrown away, so it can't touch anything real.
    func demo() async {
        model?.stop()
        do {
            let server = MockNavidrome(signIn: .proxy), folder = FileManager.default.temporaryDirectory.appending(path: "needle-demo-\(UUID().uuidString)")
            let m = try AppModel(folder: folder, network: NetworkWatch(monitored: false), secrets: Forgetful(), system: !Staging.isOn, access: .playlists)
            place.model = m; mock = server; isDemo = true; model = m; feedWidgets(m)
            await m.start()
            problem = await m.use(Server(address: try await server.start()), secret: nil)
            place.begin(first(m))
            await Staging.prepare(m, place, server)
        } catch { problem = error.localizedDescription }
    }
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
            } else if let p = stage.problem { ContentUnavailableView("needle can't start", systemImage: "exclamationmark.triangle", description: Text(p)) } else { Color.clear }
        }
        .modifier(Staging.Look())
        .task { await stage.start() }
        .onOpenURL { stage.open($0) }
    }
}
