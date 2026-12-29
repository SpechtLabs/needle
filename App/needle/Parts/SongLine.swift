import AppCore
import Library
import OpenSubsonic
import SwiftUI

/// One song in a list, with its place, its album and its length.
struct SongLine: View {
    var song: Song
    var number: Int?
    var isNow = false
    var isFresh = false
    var showsAlbum = true
    var showsCover = true
    var remove: (() -> Void)?
    @ScaledMetric(relativeTo: .body) private var height = Fit.row
    @ScaledMetric(relativeTo: .body) private var numbers = 24.0
    @ScaledMetric(relativeTo: .body) private var times = 44.0
    @Environment(AppModel.self) private var model
    @Environment(\.isWide) private var isWide
    @Environment(\.dynamicTypeSize) private var type
    @State private var isHovered = false
    var body: some View {
        HStack(spacing: 12) {
            if let number, !type.isAccessibilitySize { Text("\(number)").font(.callout).monospacedDigit().foregroundStyle(.tertiary).lineLimit(1).frame(width: numbers, alignment: .trailing) }
            if showsCover { Cover(album: model.album(of: song)).frame(width: Fit.cover, height: Fit.cover).clipShape(.rect(cornerRadius: 3)) }
            // An album says once whose it is; only guests are named again.
            Names(song: song, second: !showsCover && song.artist == model.album(of: song)?.artist ? "" : nil, isNow: isNow).frame(maxWidth: .infinity, alignment: .leading)
            if showsAlbum, isWide { Text(song.album ?? "").foregroundStyle(.secondary).lineLimit(1).frame(width: 200, alignment: .leading) }
            Group {
                if isHovered, let remove { Button("Remove", systemImage: "xmark", action: remove).labelStyle(.iconOnly).buttonStyle(.plain).help("Remove") } else { Text(Say.clock(song.duration ?? 0)).monospacedDigit() }
            }
            .foregroundStyle(.secondary).lineLimit(1).frame(width: times, alignment: .trailing)
        }
        .padding(.horizontal, 8).frame(height: height).background(isFresh ? Color.chosen : .clear, in: .rect(cornerRadius: 8)).contentShape(.rect)
        .opacity(model.canPlay(song) ? 1 : 0.45).onHover { isHovered = $0 }.help(song.title.count > 60 ? song.title : "")
        .accessibilityElement(children: .combine)
    }
}

/// Sizes that differ between a pointer and a finger.
@MainActor enum Fit {
    #if os(macOS)
    static let row = 52.0, cover = 40.0, margin = 28.0
    #else
    static let row = 60.0, cover = 46.0, margin = UIDevice.current.userInterfaceIdiom == .pad ? 32.0 : 20.0
    #endif
}

extension EnvironmentValues {
    /// The page has room for a column more than the song needs.
    @Entry var isWide = true
}

extension View {
    func plainRow() -> some View { listRowSeparator(.hidden).listRowInsets(EdgeInsets()) }
    func songList() -> some View { listStyle(.plain).scrollContentBackground(.hidden).environment(\.defaultMinListRowHeight, 1).scrollIndicators(.automatic).padding(.horizontal, -8) }
}

/// The identity of a row in a list that can be reordered by touch. It has to stay the same through `onMove`: iOS counts on exactly one
/// move there and aborts otherwise. Now and then it still draws the move twice, so once the drop is over the rows get new identities
/// and the list draws them all from the data again.
struct Placed<ID: Hashable>: Hashable { var id: ID, redraws: Int }

@MainActor func afterDrop(_ redraw: @escaping @MainActor () -> Void) {
    Task { try? await Task.sleep(for: .milliseconds(400)); withTransaction(\.disablesAnimations, true) { redraw() } }
}
