import AppCore
import OpenSubsonic
import SwiftUI
import UniformTypeIdentifiers

extension UTType { nonisolated static let needleSongs = UTType(exportedAs: "de.specht-labs.needle.songs") }

/// Songs on the way from one list to another.
struct Dragged: Codable, Transferable {
    var songs: [String]
    /// Set when they come out of what plays next, or out of a playlist: then they move instead of being added.
    var entries: [UUID] = [], playlist: String?, places: [Int] = []
    static var transferRepresentation: some TransferRepresentation { CodableRepresentation(contentType: .needleSongs) }
}

extension AppModel {
    func songs(_ d: Dragged) -> [Song] { d.songs.compactMap { catalogue.song($0) } }
    func album(of s: Song) -> Album? { catalogue.album(ofSong: s.id) }
    func isNow(_ s: Song) -> Bool { preview == nil && currentSong?.id == s.id }
    /// "8 songs · 23 min"
    static func sum(_ songs: [Song]) -> String { songs.isEmpty ? "No songs yet" : "\(Say.count(songs.count, "song")) · \(Say.length(songs.reduce(0) { $0 + ($1.duration ?? 0) }))" }
    /// Songs with the title in several places need their album to be told apart.
    func artistID(_ s: Song) -> String? {
        guard let a = album(of: s) else { return nil }
        return catalogue.artists.first { $0.name == s.artist }?.id ?? catalogue.artists.first { $0.albumIDs.contains(a.id) }?.id
    }
}

/// Title and artist, one above the other. The bars and the colour say that it's playing.
struct Names: View {
    var song: Song
    var second: String?
    var isNow = false
    /// Somebody else put it into the playlist since this account looked.
    var isNew = false
    @Environment(\.dynamicTypeSize) private var type
    var body: some View {
        VStack(alignment: .leading, spacing: 1) {
            HStack(spacing: 5) {
                if isNow { Bars().foregroundStyle(Color.needle) }
                Text(song.title).fontWeight(.medium).foregroundStyle(isNow ? AnyShapeStyle(Color.needle) : AnyShapeStyle(.primary)).lineLimit(type.isAccessibilitySize ? 2 : 1).minimumScaleFactor(type.isAccessibilitySize ? 0.8 : 1)
            }
            if second != "" || isNew { (isNew ? Text("\(second ?? song.artist ?? "") · \(Text("new").foregroundStyle(Color.needle).fontWeight(.semibold))") : Text(second ?? song.artist ?? "")).small().lineLimit(type.isAccessibilitySize ? 2 : 1) }
        }.truncationMode(.tail)
    }
}

/// Three bars, standing still.
struct Bars: View {
    @ScaledMetric private var h = 10.0
    var body: some View {
        HStack(alignment: .bottom, spacing: h * 0.19) { ForEach([0.6, 1, 0.75], id: \.self) { Capsule().frame(width: h * 0.24, height: h * $0) } }.accessibilityLabel("Playing")
    }
}

/// Redraws its content while music plays, as often as it asks.
struct Ticking<Content: View>: View {
    var every: Double
    @ViewBuilder var content: () -> Content
    @Environment(AppModel.self) private var model
    var body: some View { TimelineView(.periodic(from: .now, by: model.now.phase == .playing ? every : 3600)) { _ in content() } }
}

/// How far the song is, as one line. Dragging along it seeks when it's let go.
struct SeekBar: View {
    var height = 4.0
    /// The times stand below the line instead of beside it.
    var isStacked = false
    @Environment(AppModel.self) private var model
    @State private var held: Double?

    private func line(_ at: Double, _ length: Double) -> some View {
        GeometryReader { g in
            ZStack(alignment: .leading) { Capsule().fill(.quaternary); Capsule().fill(.primary).frame(width: length > 0 ? max(height, g.size.width * min(1, at / length)) : 0) }
                .frame(height: held == nil ? height : height + 2).frame(maxHeight: .infinity).contentShape(.rect)
                .gesture(DragGesture(minimumDistance: 0).onChanged { held = min(1, max(0, $0.location.x / g.size.width)) * length }.onEnded { _ in if let s = held { run { await model.seek(to: s); held = nil } } })
        }
    }

    var body: some View {
        let length = model.currentSong?.duration ?? 0
        Ticking(every: 0.5) {
            let at = held ?? model.position()
            if isStacked {
                VStack(spacing: 2) {
                    line(at, length).frame(height: 26)
                    HStack { Text(Say.clock(at)); Spacer(); Text("-" + Say.clock(length - at)) }.font(.footnote).foregroundStyle(.secondary).monospacedDigit()
                }
            } else {
                HStack(spacing: 8) {
                    Text(Say.clock(at)).small().monospacedDigit().frame(minWidth: 32, alignment: .leading)
                    line(at, length).frame(height: 18)
                    Text("-" + Say.clock(length - at)).small().monospacedDigit().frame(minWidth: 36, alignment: .trailing)
                }
            }
        }
        .disabled(model.currentSong == nil || model.preview != nil && model.controlled == nil)
        .accessibilityElement().accessibilityLabel("Position").accessibilityValue("\(Say.clock(model.position())) of \(Say.clock(length))")
        .accessibilityAdjustableAction { d in run { await model.seek(to: min(length, max(0, model.position() + (d == .increment ? 15 : -15)))) } }
    }
}

struct Transport: View {
    var size = 17.0
    var gap = 22.0
    @Environment(AppModel.self) private var model
    var body: some View {
        HStack(spacing: gap) {
            Button("Previous Song", systemImage: "backward.fill") { run { await model.previous() } }.font(.system(size: size * 0.85)).modifier(Reach(size: size))
            Button(model.isPlaying ? "Pause" : "Play", systemImage: model.isPlaying ? "pause.fill" : "play.fill") { run { await model.toggle() } }.font(.system(size: size * 1.35)).frame(width: size * 1.6).modifier(Reach(size: size))
            Button("Next Song", systemImage: "forward.fill") { run { await model.next() } }.font(.system(size: size * 0.85)).modifier(Reach(size: size))
        }
        .labelStyle(.iconOnly).buttonStyle(.plain).disabled(model.queue.isEmpty)
    }
}

/// A finger needs more than the drawing.
private struct Reach: ViewModifier {
    var size: Double
    func body(content: Content) -> some View {
        #if os(iOS)
        content.contentShape(.rect.inset(by: -max(0, (48 - size) / 2)))
        #else
        content
        #endif
    }
}

/// Everything that can be done with songs in a list, for its menu.
struct SongMenu: View {
    var songs: [Song]
    /// In the player, for the song that's on already.
    var isOn = false
    @Environment(AppModel.self) private var model
    @Environment(Place.self) private var place
    var body: some View {
        if !isOn {
            Button("Play Next") { place.perform(.next, songs) }
            Button("Add to Queue") { place.perform(.queue, songs) }
        }
        let loved = songs.allSatisfy(model.isLoved)
        Button(loved ? "Remove from Favorites" : "Add to Favorites") { model.love(songs, !loved); place.say(loved ? "Removed from Favorites" : "Added to Favorites") }
        // One menu item that opens, so that nothing about stars stands on a page.
        let all = Set(songs.map(model.rating)), rating = all.count == 1 ? all.first! : -1
        Menu(rating > 0 ? "Rating: \(Say.count(rating, "Star"))" : "Rating") {
            Picker("Rating", selection: Binding { rating } set: { n in model.rate(songs, n); place.say(n == 0 ? "Rating removed" : "Rated \(Say.count(n, "star"))") }) {
                ForEach([5, 4, 3, 2, 1], id: \.self) { Text(Say.count($0, "Star")).tag($0) }
                Text("None").tag(0)
            }
            .pickerStyle(.inline).labelsHidden()
        }
        // An album by one artist speaks of that one, a mixed list only of its songs.
        SteerMenu(songs: songs, artist: Set(songs.compactMap { $0.mainArtist?.id }).count == 1 ? songs[0].mainArtist : nil) { place.say($0) }.labelStyle(.titleOnly)
        if songs.count == 1, !isOn { Button(model.preview?.song == songs[0] ? "Stop Preview" : "Preview") { place.listen(songs[0]) } }
        SongDownloadItem(songs: songs)
        Divider()
        Menu("Add to Playlist") {
            PlaylistItems { place.add(songs, to: $0) }
            if !model.addable.isEmpty { Divider() }
            Button("New Playlist") { place.newPlaylist(with: songs) }
        }
        if songs.count == 1, let a = model.album(of: songs[0]) {
            Divider()
            Button("Go to Album") { place.open(.album(a.id)) }
            if let id = model.artistID(songs[0]) { Button("Go to Artist") { place.open(.artist(id)) } }
        }
    }
}

struct QuietButton: ButtonStyle {
    @Environment(\.isEnabled) private var isEnabled
    func makeBody(configuration c: Configuration) -> some View {
        c.label.fontWeight(.medium).lineLimit(1).padding(.vertical, 4).padding(.horizontal, 10)
            .background(c.isPressed ? Color.chosen : Color.fill, in: .rect(cornerRadius: 6)).opacity(isEnabled ? 1 : 0.4).contentShape(.rect)
    }
}

/// The one button a first screen is about.
struct InkButton: ButtonStyle {
    var isPrimary = false
    @Environment(\.isEnabled) private var isEnabled
    func makeBody(configuration c: Configuration) -> some View {
        c.label.fontWeight(.semibold).lineLimit(1).padding(.vertical, 7).padding(.horizontal, 16)
            .foregroundStyle(isPrimary ? Color.page : .primary).background(isPrimary ? AnyShapeStyle(.primary) : AnyShapeStyle(.quaternary), in: .capsule)
            .opacity(!isEnabled ? 0.4 : c.isPressed ? 0.7 : 1).contentShape(.capsule)
    }
}
