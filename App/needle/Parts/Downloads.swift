import AppCore
import Library
import OpenSubsonic
import SwiftUI

/// Whether something is on this device for good: a filled arrow when it is, a ring that fills while it's on its way, dots while it
/// waits. Music that only came with playing has no mark, because it may be gone again when somebody counts on it.
struct DownloadMark: View {
    var state: AppModel.Presence
    @ScaledMetric(relativeTo: .footnote) private var size = 13.0
    var body: some View {
        switch state {
        case .kept: Image(systemName: "arrow.down.circle.fill").font(.system(size: size)).foregroundStyle(.secondary).accessibilityLabel("Downloaded")
        case .arriving(let part): DownloadRing(part: part, line: 2).frame(width: size - 1, height: size - 1).foregroundStyle(.secondary).accessibilityLabel("Downloading")
        case .waiting: Image(systemName: "arrow.down.circle.dotted").font(.system(size: size)).foregroundStyle(.tertiary).accessibilityLabel("Waiting to download")
        case .here, .away: EmptyView()
        }
    }
}

struct DownloadRing: View {
    var part: Double, line: Double
    var body: some View {
        ZStack { Circle().stroke(.quaternary, lineWidth: line); Circle().trim(from: 0, to: max(0.04, part)).stroke(style: StrokeStyle(lineWidth: line, lineCap: .round)).rotationEffect(.degrees(-90)) }
            .padding(line / 2).animation(.easeOut(duration: 0.3), value: part)
    }
}

extension AppModel {
    /// For lists of playlists and albums, where only the ones somebody downloaded say anything.
    func mark(_ s: QueueSource) -> Presence { isKept(s) ? presence(s) : .away }
    /// What the Mac says beside the button, which already tells how far it is.
    func waits(_ s: QueueSource) -> String { mark(s) == .waiting ? " · Downloads \(isOffline ? "when the server is back" : "on Wi-Fi")" : "" }
    /// "Downloaded", or how far it is and what it waits for. Nothing for what nobody asked to download.
    func standing(_ s: QueueSource) -> String? {
        guard isKept(s) else { return nil }
        let n = arrived(s)
        if n.of == 0 { return nil }
        if n.here == n.of { return "Downloaded" }
        return "\(n.here) of \(n.of) downloaded" + (isOffline ? ", the rest when the server is back" : isFree ? "" : ", the rest on Wi-Fi")
    }
    static func whole(_ songs: [Song], in model: AppModel) -> QueueSource? {
        guard songs.count > 1, let a = model.album(of: songs[0]), a.songs.count == songs.count, zip(a.songs, songs).allSatisfy({ $0.id == $1.id }) else { return nil }
        return QueueSource(.album, id: a.id, title: a.name)
    }
}

extension Place {
    func download(_ s: QueueSource, _ model: AppModel) {
        run { await model.keep(s) }
        say(model.isOffline ? "Downloads when the server is back" : model.isFree ? "Downloading \(s.title)" : "Downloads on Wi-Fi")
    }
    func undownload(_ s: QueueSource, _ model: AppModel) { run { await model.release(s) }; say("Download removed") }
}

/// The button on a playlist, an album and Favorites. Taking a download away asks first: it's easily done by mistake, and may only
/// show in the air.
struct DownloadButton: View {
    var source: QueueSource
    @Environment(AppModel.self) private var model
    @Environment(Place.self) private var place
    @State private var isAsking = false
    var body: some View {
        let state = model.mark(source), isKept = model.isKept(source)
        Button { if isKept { isAsking = true } else { place.download(source, model) } } label: { label(state) }
            .accessibilityLabel(state == .kept ? "Downloaded" : isKept ? "Downloading" : "Download").accessibilityValue(state == .kept ? "" : model.standing(source) ?? "")
            .help(isKept ? "Remove the download" : "Download to this \(Say.device), to play it without a connection")
            .confirmationDialog(state == .kept ? "Remove the download of “\(source.title)”?" : "Stop downloading “\(source.title)”?", isPresented: $isAsking, titleVisibility: .visible) {
                Button(state == .kept ? "Remove Download" : "Stop Downloading", role: .destructive) { place.undownload(source, model) }
            } message: { Text("It stays in your library, and plays from the server.") }
    }
    @ViewBuilder private func label(_ state: AppModel.Presence) -> some View {
        #if os(macOS)
        let n = model.arrived(source)
        switch state {
        case .kept: Label("Downloaded", systemImage: "arrow.down.circle.fill")
        case .arriving(let part): HStack(spacing: 6) { DownloadRing(part: part, line: 2).frame(width: 12, height: 12); Text("\(n.here) of \(n.of)").monospacedDigit() }
        case .waiting: Label("Waiting", systemImage: "arrow.down.circle.dotted")
        default: Label("Download", systemImage: "arrow.down")
        }
        #else
        switch state {
        case .kept: Image(systemName: "arrow.down.circle.fill")
        case .arriving(let part): DownloadRing(part: part, line: 2.5).frame(width: 20, height: 20)
        case .waiting: Image(systemName: "arrow.down.circle.dotted")
        default: Image(systemName: "arrow.down")
        }
        #endif
    }
}

/// The same in a menu.
struct DownloadItem: View {
    var source: QueueSource
    @Environment(AppModel.self) private var model
    @Environment(Place.self) private var place
    var body: some View {
        if model.isKept(source) { Button("Remove Download", systemImage: "arrow.down.circle.fill") { place.undownload(source, model) } }
        else { Button("Download", systemImage: "arrow.down.circle") { place.download(source, model) } }
    }
}

/// For songs in a list. One that came with a playlist says so, since it goes and stays with it.
struct SongDownloadItem: View {
    var songs: [Song]
    @Environment(AppModel.self) private var model
    @Environment(Place.self) private var place
    var body: some View {
        let missing = songs.filter { !model.keptSongs.contains($0.id) }
        if let album = AppModel.whole(songs, in: model) { DownloadItem(source: album).labelStyle(.titleOnly) }
        else if !missing.isEmpty {
            Button("Download") { run { await model.keep(missing) }; place.say(model.isOffline ? "Downloads when the server is back" : model.isFree ? "Downloading \(Say.count(missing.count, "song"))" : "Downloads on Wi-Fi") }
        } else if songs.contains(where: model.isKeptByItself) {
            Button("Remove Download") { run { await model.release(songs) }; place.say(songs.compactMap(model.keeper).first.map { "Stays downloaded with \($0.title)" } ?? "Download removed") }
        } else if let k = songs.first.flatMap(model.keeper) { Button("Downloaded with “\(k.title)”") {}.disabled(true) }
    }
}
