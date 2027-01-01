import AppCore
import Library
import OpenSubsonic
import SwiftUI

/// Title of a page with what can be done with all of it.
struct Head<Buttons: View>: View {
    var title: String, meta: String
    /// It has no name of its own yet.
    var isPale = false
    @ViewBuilder var buttons: () -> Buttons
    @Environment(Place.self) private var place
    #if os(macOS)
    static var size: Double { 42 }
    static var top: Double { 44 }
    #else
    static var size: Double { 36 }
    static var top: Double { 4 }
    #endif
    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            Text(title).headline(title.count > 40 ? 28 : Self.size).lineLimit(2).minimumScaleFactor(0.6).foregroundStyle(isPale ? .tertiary : .primary).accessibilityAddTraits(.isHeader)
            ViewThatFits(in: .horizontal) {
                HStack(spacing: 8) { Text(meta).foregroundStyle(.secondary).monospacedDigit().fixedSize(); Spacer(minLength: 8); actions }.frame(minHeight: 26)
                VStack(alignment: .leading, spacing: 10) { Text(meta).foregroundStyle(.secondary).monospacedDigit(); HStack(spacing: 8) { actions } }
            }
        }
        .padding(.top, Self.top).padding(.bottom, 10)
        #if os(macOS)
        .overlay(alignment: .topLeading) { if !place.back.isEmpty { Button("Back", systemImage: "chevron.left") { place.goBack() }.labelStyle(.iconOnly).buttonStyle(.plain).foregroundStyle(.secondary).padding(.vertical, 6).padding(.trailing, 10).contentShape(.rect).padding(.top, 14).help("Back (⌘[)") } }
        #endif
    }
}
private extension Head {
    var actions: some View { buttons().buttonStyle(QuietButton()).fixedSize() }
}
extension Head where Buttons == EmptyView { init(title: String, meta: String) { self.init(title: title, meta: meta) { EmptyView() } } }

/// Puts on what the page shows, and pauses it once it's on.
struct PlayButton: View {
    var source: QueueSource, songs: [Song]
    @Environment(AppModel.self) private var model
    var body: some View {
        let plays = model.plays(source)
        Button { run { await model.playOrPause(source, songs) } } label: {
            // As wide as the longer word, so nothing beside it moves.
            Text("Pause").hidden().overlay { Text(plays ? "Pause" : "Play") }
        }
        .disabled(songs.isEmpty).accessibilityLabel(plays ? "Pause" : "Play")
    }
}

struct PlaylistHead: View {
    var playlist: SavedPlaylist
    @Environment(AppModel.self) private var model
    var body: some View {
        let there = model.songs(playlist), source = QueueSource(.playlist, id: playlist.id, title: playlist.name)
        VStack(alignment: .leading, spacing: 0) {
        Head(title: playlist.name, meta: AppModel.sum(there) + (playlist.isReadOnly && playlist.from == nil ? " · Can't be changed here" : "") + (model.company(playlist).map { " · \($0)" } ?? "") + model.waits(source)) {
            PlayButton(source: source, songs: there)
            Button("Shuffle") { run { await model.shuffle(source, there) } }.disabled(there.isEmpty)
            ShareButton(playlist: playlist).labelStyle(.iconOnly)
            if !there.isEmpty { DownloadButton(source: source) }
        }
        if let about = playlist.sentence { Text(about).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true).frame(maxWidth: 680, alignment: .leading).padding(.bottom, 12) }
        }
    }
}

struct EmptyNote: View {
    var body: some View { Text("Empty. Songs you add stand here, in the order you add them.").foregroundStyle(.secondary).padding(.leading, 36).frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .leading) }
}
