import AppCore
import Library
import OpenSubsonic
import SwiftUI

/// The song that plays, and under it what comes next.
struct PlayingColumn: View {
    @Environment(AppModel.self) private var model
    @Environment(Place.self) private var place
    var body: some View { VStack(spacing: 0) { ElsewhereNote().padding([.horizontal, .top], 12); playing; if model.queue.isEmpty || place.page == .upNext { Spacer(minLength: 0) } else { queue } } }

    @ViewBuilder private var queue: some View {
        #if os(macOS)
        QueueList().padding(.horizontal, 18)
        #else
        TouchQueue(part: .column)
        #endif
    }

    private var playing: some View {
        VStack(alignment: .leading, spacing: 0) {
            if let s = model.currentSong {
                HStack(spacing: 14) {
                    Button { place.showsPlayer = true } label: { Cover(album: model.currentAlbum, size: .full).frame(width: 120, height: 120).clipShape(.rect(cornerRadius: 5)) }.buttonStyle(.plain).accessibilityLabel("Now Playing").help("Now Playing (⌘0)")
                    VStack(alignment: .leading, spacing: 3) {
                        Text(s.title).headline(20).lineLimit(3).help(s.title)
                        Button(s.artist ?? "") { if let id = model.artistID(s) { place.open(.artist(id)) } }.buttonStyle(.plain).foregroundStyle(.secondary).lineLimit(2)
                        from.font(.callout).foregroundStyle(.secondary)
                    }
                }
                .contextMenu { SongMenu(songs: [s]) }.draggable(Dragged(songs: [s.id]))
                SeekBar().padding(.top, 12)
                HStack(spacing: 0) {
                    Transport(); Spacer(minLength: 8)
                    #if os(iOS)
                    Button("Shuffle", systemImage: "shuffle") { run { await model.setShuffled(!model.queue.isShuffled) } }.modifier(Switched(isOn: model.queue.isShuffled))
                    Button("Repeat", systemImage: model.now.repeat == .one ? "repeat.1" : "repeat") { run { await model.setRepeat(model.now.repeat == .off ? .all : model.now.repeat == .all ? .one : .off) } }.modifier(Switched(isOn: model.now.repeat != .off))
                    #endif
                    SoundControls(isNamedBelow: true)
                }
                .padding(.top, 4)
                if model.controlled != nil { DeviceButton(isNamed: true).font(.callout).foregroundStyle(.secondary).padding(.top, 8) }
                if let p = model.soundPath { ViewThatFits(in: .horizontal) { Text(p.line + (p.isCopyChanged ? "" : ", as it is on the server")).lineLimit(1); Text(p.line) }.font(.callout).foregroundStyle(.secondary).padding(.top, 8).help(p.steps.map { "\($0.title): \($0.text)" + ($0.note.map { ". \($0)" } ?? "") }.joined(separator: "\n")) }
                // Away from the controls, so nobody adds a song when they meant to skip it.
                HStack { into(s); Spacer(minLength: 8); Heart(song: s, size: 16).foregroundStyle(model.isLoved(s) ? .primary : .secondary).frame(height: 28) }.padding(.top, 14)
            } else {
                Text("Nothing is playing").headline(20)
                Text("Pick a playlist, or look up a song.").foregroundStyle(.secondary).padding(.top, 4)
            }
        }
        .padding(.horizontal, 18).padding(.top, 20).padding(.bottom, 12).frame(maxWidth: .infinity, alignment: .leading)
        .overlay(alignment: .bottom) { Rectangle().fill(Color.hair).frame(height: 1) }
    }

    @ViewBuilder private var from: some View {
        if model.preview != nil, model.controlled == nil { Text("Paused for the preview") } else if let s = model.queue.source {
            Button(model.queue.current?.isAdded == true ? "then back to \(s.title)" : "from \(s.title)") {
                place.open(s.page)
            }
            .buttonStyle(.plain).lineLimit(2).multilineTextAlignment(.leading).fixedSize(horizontal: false, vertical: true)
        }
    }
    /// The song that's heard into the open playlist, or into any.
    @ViewBuilder private func into(_ s: Song) -> some View {
        if let p = place.playlist, !p.isReadOnly {
            if let n = p.songIDs.firstIndex(of: s.id) { Text("Number \(n + 1) in this list").small() } else { Button("Add to \(p.name)") { place.perform(.add, [s]) }.buttonStyle(QuietButton()) }
        } else {
            Menu("Add to Playlist") { ForEach(model.playlists.filter { !$0.isReadOnly }) { p in Button(p.name) { place.add([s], to: p) } } }.menuStyle(.button).buttonStyle(QuietButton()).menuIndicator(.hidden).fixedSize().disabled(model.playlists.isEmpty)
        }
    }
}
