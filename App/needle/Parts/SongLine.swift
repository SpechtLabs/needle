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
    var hasMenu = true
    var remove: (() -> Void)?
    /// Who put it into the playlist, where that could be several people.
    var by: Person?
    var isNew = false
    @ScaledMetric(relativeTo: .body) private var height = Fit.row
    @ScaledMetric(relativeTo: .body) private var numbers = 24.0
    @ScaledMetric(relativeTo: .body) private var times = 44.0
    @Environment(AppModel.self) private var model
    @Environment(\.isWide) private var isWide
    @Environment(Place.self) private var place
    @Environment(\.dynamicTypeSize) private var type
    /// Room at the end of the row, where the list has its letters.
    @Environment(\.rowEnd) private var clear
    @State private var isHovered = false
    var body: some View {
        HStack(spacing: 12) {
            if let number, !type.isAccessibilitySize { Text("\(number)").font(.callout).monospacedDigit().foregroundStyle(.tertiary).lineLimit(1).frame(width: numbers, alignment: .trailing) }
            if showsCover { Thumb(album: model.album(of: song)) }
            // An album says once whose it is; only guests are named again.
            Names(song: song, second: !showsCover && song.artist == model.album(of: song)?.artist ? "" : nil, isNow: isNow, isNew: isNew).frame(maxWidth: .infinity, alignment: .leading)
            if showsAlbum, isWide { Text(song.album ?? "").foregroundStyle(.secondary).lineLimit(1).frame(width: 200, alignment: .leading) }
            // Where there are columns it has one too, or they'd jump from row to row.
            DownloadMark(state: model.presence(song)).frame(minWidth: place.isPhone ? 0 : 15)
            if let by { Face(person: by, size: 24).help(by.name.isEmpty ? "Added by you" : "Added by \(by.name)") }
            #if os(iOS)
            // On a phone the commands are worth more than the length.
            if !place.isPhone { length }
            if hasMenu {
                Menu { SongMenu(songs: [song]); if let remove { Divider(); Button("Remove from Playlist", systemImage: "minus.circle", role: .destructive, action: remove) } } label: { Image(systemName: "ellipsis").foregroundStyle(.secondary).frame(width: 40, height: 44).contentShape(.rect) }.buttonStyle(.borderless).tint(.primary).padding(.trailing, -8 + clear).accessibilityHidden(true)
            }
            #else
            length
            #endif
        }
        .padding(.horizontal, 8).frame(minHeight: height, maxHeight: type.isAccessibilitySize ? nil : height).background(isFresh ? Color.chosen : .clear, in: .rect(cornerRadius: 8)).contentShape(.rect)
        .opacity(model.canPlay(song) ? 1 : 0.45).onHover { isHovered = $0 }.help(song.title.count > 60 ? song.title : "")
        .accessibilityElement(children: .combine)
    }
    private var length: some View {
            Group {
                if isHovered, let remove { Button("Remove", systemImage: "xmark", action: remove).labelStyle(.iconOnly).buttonStyle(.plain).help("Remove") } else { Text(Say.clock(song.duration ?? 0)).monospacedDigit() }
            }
            .foregroundStyle(.secondary).lineLimit(1).frame(width: times, alignment: .trailing)
    }
}

/// Sizes that differ between a pointer and a finger.
@MainActor enum Fit {
    #if os(macOS)
    static let row = 52.0, cover = 40.0, margin = 28.0, side = 28.0
    #else
    static let row = 60.0, cover = 46.0, margin = isPad ? 32.0 : 20.0
    /// From the edge of a page to what's on it, the same as the system's titles.
    static let side = isPad ? 28.0 : 16.0
    static let isPad = UIDevice.current.userInterfaceIdiom == .pad && !Staging.isDuo
    #endif
}

extension EnvironmentValues {
    /// The page has room for a column more than the song needs.
    @Entry var isWide = true
    /// On a phone lists go from edge to edge, so that a head can fill the width; the rows keep this distance themselves.
    @Entry var rowInset = 0.0
    @Entry var rowEnd = 0.0
    /// What lies behind the rows, where it isn't the page.
    @Entry var rowGround = Color.page
}

private struct PlainRow: ViewModifier {
    @Environment(\.rowInset) private var inset
    @Environment(\.rowGround) private var ground
    func body(content: Content) -> some View {
        #if os(macOS)
        content.listRowSeparator(.hidden).listRowInsets(EdgeInsets())
        #else
        // Without a colour of its own a row is pure black in dark appearance.
        content.listRowSeparator(.hidden).listRowInsets(EdgeInsets(top: 0, leading: inset, bottom: 0, trailing: inset)).listRowBackground(ground)
        #endif
    }
}
private struct SongListLook: ViewModifier {
    @Environment(\.rowInset) private var inset
    func body(content: Content) -> some View { content.listStyle(.plain).scrollContentBackground(.hidden).environment(\.defaultMinListRowHeight, 1).scrollIndicators(.automatic).padding(.horizontal, inset > 0 ? 0 : -8) }
}

extension View {
    func plainRow() -> some View { modifier(PlainRow()) }
    func songList() -> some View { modifier(SongListLook()) }
    /// Pulling the page down asks the server now. `everything` reads the albums again too, with the ratings from elsewhere.
    func pulls(everything: Bool = false) -> some View { modifier(Pulls(everything: everything)) }
}

private struct Pulls: ViewModifier {
    var everything: Bool
    @Environment(AppModel.self) private var model
    // In a task of its own: a page that's drawn again would stop it halfway.
    func body(content: Content) -> some View { content.refreshable { await Task { await model.refresh(force: everything) }.value } }
}

/// The identity of a row in a list that can be reordered by touch. It has to stay the same through `onMove`: iOS counts on exactly one
/// move there and aborts otherwise. Now and then it still draws the move twice, so once the drop is over the rows get new identities
/// and the list draws them all from the data again.
struct Placed<ID: Hashable>: Hashable { var id: ID, redraws: Int }

@MainActor func afterDrop(_ redraw: @escaping @MainActor () -> Void) {
    Task { try? await Task.sleep(for: .milliseconds(400)); withTransaction(\.disablesAnimations, true) { redraw() } }
}
