#if os(macOS)
import AppCore
import OpenSubsonic
import SwiftUI

/// The line songs are typed into. It says what happened and offers to take it back.
struct Line: View {
    var prompt: String
    var symbol = "plus"
    @Environment(AppModel.self) private var model
    @Environment(Place.self) private var place
    @FocusState private var isFocused: Bool
    @State private var monitor: Any?
    static let height = 52.0

    var body: some View {
        @Bindable var place = place
        HStack(spacing: 12) {
            Image(systemName: symbol).font(.system(size: 13, weight: .medium)).foregroundStyle(.secondary).frame(width: 24, alignment: .trailing).accessibilityHidden(true)
            TextField(prompt, text: $place.text).textFieldStyle(.plain).font(.system(size: 17)).focused($isFocused).autocorrectionDisabled()
            trailing
        }
        .padding(.trailing, 8).frame(height: Self.height)
        .overlay(alignment: .top) { Rectangle().fill(Color.hair).frame(height: 1) }.overlay(alignment: .bottom) { Rectangle().fill(isFocused ? AnyShapeStyle(.tertiary) : AnyShapeStyle(Color.hair)).frame(height: 1) }
        .onChange(of: place.focusCalls) { isFocused = true }
        .onAppear { watch() }
        // Not in onAppear: there the line of the page before still has the keyboard, and gives it to nobody.
        .task { if place.page == .search || place.message != nil { try? await Task.sleep(for: .milliseconds(50)); isFocused = true } }
        .onDisappear { if let monitor { NSEvent.removeMonitor(monitor) }; monitor = nil }
    }

    @ViewBuilder private var trailing: some View {
        if let m = place.message {
            Text(m.text).foregroundStyle(.secondary).lineLimit(1)
            if m.canUndo { Button { place.undo() } label: { Keyed("Undo", "⌘Z") }.buttonStyle(QuietButton()) }
            if let p = m.open { Button("Open") { place.open(p) }.buttonStyle(QuietButton()) }
            if let d = m.save { Button("Save") { place.saveDraft(d) }.buttonStyle(QuietButton()) }
            if !m.again.isEmpty { Button("Add Again") { place.perform(.add, m.again, evenIfIn: true) }.buttonStyle(QuietButton()) }
        } else if place.isSuggesting {
            if case .found(let s) = model.suggesting { Text("\(Say.count(s.count, "song")) that might fit").foregroundStyle(.secondary).lineLimit(1) }
            Button { place.endSuggesting() } label: { Keyed("Done", "esc") }.buttonStyle(QuietButton())
        } else {
            if place.isSplit { Text(Say.count(place.found.count, "song")).foregroundStyle(.secondary).monospacedDigit() }
            if place.canSuggest { Button { place.suggest() } label: { Keyed("Suggest", "⌘J") }.buttonStyle(QuietButton()).help("Songs from your library that might fit. Type first to say what you're after.") }
        }
        if !place.isSplit, place.canDescribeChange, let p = place.playlist { Button("Change in Words", systemImage: "pencil.line") { place.describe(changing: p) }.labelStyle(.iconOnly).buttonStyle(QuietButton()).help("Change this playlist in words") }
    }

    /// The field keeps the keyboard while the arrows walk through the results. A text field takes these keys for
    /// itself, so they're caught before it. While an input method composes, as for Japanese, they belong to it.
    private func watch() {
        guard monitor == nil else { return }
        monitor = NSEvent.addLocalMonitorForEvents(matching: .keyDown) { e in
            let isOurs = MainActor.assumeIsolated { isFocused && !place.showsPlayer && !((e.window?.firstResponder as? NSTextView)?.hasMarkedText() ?? false) && take(e.keyCode, e.modifierFlags) }
            return isOurs ? nil : e
        }
    }
    private func take(_ key: UInt16, _ flags: NSEvent.ModifierFlags) -> Bool {
        switch key {
        case 125: place.move(1, extend: flags.contains(.shift))
        case 126: place.move(-1, extend: flags.contains(.shift))
        case 36, 76:
            guard place.isSplit else { return false }
            place.enter(flags.contains(.command) ? .next : flags.contains(.shift) ? .queue : flags.contains(.option) ? .play : nil)
        case 49 where flags.contains(.option): if let s = place.rows.first(where: { $0.id == place.selected })?.song { place.listen(s) }
        case 53: if !place.escape() { isFocused = false }
        default: return false
        }
        return true
    }
}

/// A command with its key.
struct Keyed: View {
    var name: String, key: String
    @Environment(\.isWide) private var isWide
    init(_ name: String, _ key: String) { self.name = name; self.key = key }
    var body: some View { HStack(spacing: 6) { Text(name); if isWide { Text(key).foregroundStyle(.secondary).fontWeight(.regular) } }.accessibilityElement().accessibilityLabel(name) }
}

/// What was found or suggested.
struct Results: View {
    @Environment(AppModel.self) private var model
    @Environment(Place.self) private var place

    var body: some View {
        Group {
            if place.isAskingWithoutModel {
                Note("Your server has no model to ask. needle can ask Apple's model on this Mac instead.") { SettingsLink { Text("Choose in Settings…") }.buttonStyle(QuietButton()) }
            } else if case .looking = model.suggesting {
                Note("Looking through your library for songs that fit.") { ProgressView().controlSize(.small) }
            } else if case .failed(let why) = model.suggesting {
                Note(why) { Button("Try Again") { place.suggest() }.buttonStyle(QuietButton()) }
            } else if place.rows.isEmpty {
                Note("No song, artist or album matches “\(place.text)”.") { EmptyView() }
            } else {
                ScrollViewReader { reader in
                    ScrollView {
                        LazyVStack(spacing: 0) { ForEach(place.rows) { ResultRow(row: $0).id($0.id) } }.padding(.vertical, 4)
                    }
                    .onChange(of: place.selected) { _, id in if let id { reader.scrollTo(id) } }
                    .onChange(of: place.text) { if let id = place.rows.first?.id { reader.scrollTo(id, anchor: .top) } }
                }
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
    }

    private struct Note<Action: View>: View {
        var text: String
        @ViewBuilder var action: () -> Action
        init(_ text: String, @ViewBuilder action: @escaping () -> Action) { self.text = text; self.action = action }
        var body: some View { VStack(alignment: .leading, spacing: 12) { Text(text).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true); action() }.frame(maxWidth: 520, alignment: .leading).padding(.top, 20).padding(.leading, 36).frame(maxWidth: .infinity, alignment: .leading) }
    }
}

private struct ResultRow: View {
    var row: Place.Row
    @Environment(AppModel.self) private var model
    @Environment(Place.self) private var place
    @State private var isHovered = false

    var body: some View {
        let s = row.song, isChosen = place.selected == s.id, isHeard = model.preview?.song == s, songs = place.songs(for: s.id), can = model.canPlay(s)
        HStack(spacing: 12) {
            Cover(album: model.album(of: s)).frame(width: 32, height: 32).clipShape(.rect(cornerRadius: 3))
                .overlay { if isHovered || isHeard { Button(isHeard ? "Stop Preview" : "Preview", systemImage: isHeard ? "stop.fill" : "play.fill") { place.listen(s) }.labelStyle(.iconOnly).buttonStyle(.plain).foregroundStyle(.white).font(.system(size: 12)).frame(width: 32, height: 32).background(.black.opacity(0.5), in: .rect(cornerRadius: 3)).help(isHeard ? "Back to the music" : "Listen without changing what plays (⌥Space)") } }
            Names(song: s, second: "\(s.artist ?? "") · \(row.reason ?? s.album ?? "")", isNow: model.isNow(s)).opacity(can ? 1 : 0.45).layoutPriority(1)
            Spacer(minLength: 0)
            if isHeard { Listening() } else if isChosen || isHovered {
                let main = place.primary
                Button { place.perform(.next, songs) } label: { Keyed("Play Next", main == .next ? "↩" : "⌘↩") }.fixedSize()
                Button { place.perform(.queue, songs) } label: { Keyed("Add to Queue", main == .queue ? "↩" : "⇧↩") }.fixedSize()
            } else if let i = model.queue.added.firstIndex(where: { $0.songID == s.id }) { Text(i == 0 ? "Next" : "In queue").small().fixedSize() }
            DownloadMark(state: model.presence(s))
            Text(Say.clock(s.duration ?? 0)).small().monospacedDigit().frame(width: 40, alignment: .trailing)
            if let p = place.playlist, !p.isReadOnly {
                if let n = p.songIDs.firstIndex(of: s.id) { Text("\(n + 1)").small().monospacedDigit().frame(width: 24).help("Already in, number \(n + 1)") }
                else { Button("Add to \(p.name)", systemImage: "plus") { place.perform(.add, songs) }.labelStyle(.iconOnly).buttonStyle(.plain).frame(width: 24, height: 24).contentShape(.rect).help("Add to \(p.name) (↩)") }
            }
        }
        .buttonStyle(RowButton())
        .padding(.leading, place.page == .search ? 8 : 44).padding(.trailing, 8).frame(height: 44)
        .background(isChosen || place.picked.contains(s.id) ? Color.chosen : .clear, in: .rect(cornerRadius: 8)).contentShape(.rect)
        .onHover { isHovered = $0 }
        .gesture(TapGesture(count: 2).onEnded { place.perform(.play, [s]) })
        .simultaneousGesture(TapGesture().onEnded { click(s) })
        .contextMenu { Button("Play") { place.perform(.play, [s]) }.disabled(!can); if let p = place.playlist, !p.isReadOnly { Button("Add to \(p.name)") { place.perform(.add, songs) } }; SongMenu(songs: songs) }
        .draggable(Dragged(songs: songs.map(\.id)))
        .accessibilityElement(children: .combine).accessibilityAddTraits(isChosen ? .isSelected : [])
    }

    private func click(_ s: Song) {
        let flags = NSEvent.modifierFlags, rows = place.rows
        if flags.contains(.command) { if place.picked.isEmpty, let o = place.selected { place.picked = [o] }; if place.picked.contains(s.id) { place.picked.remove(s.id) } else { place.picked.insert(s.id) } }
        else if flags.contains(.shift), let a = rows.firstIndex(where: { $0.id == place.selected }), let b = rows.firstIndex(where: { $0.id == s.id }) { place.picked = Set(rows[min(a, b)...max(a, b)].map(\.id)) }
        else { place.picked = [] }
        place.selected = s.id; place.focus()
    }
}

struct RowButton: ButtonStyle {
    func makeBody(configuration c: Configuration) -> some View { c.label.font(.system(size: 12, weight: .medium)).padding(.horizontal, 8).frame(height: 24).background(c.isPressed ? Color.chosen : .page, in: .rect(cornerRadius: 6)).overlay { RoundedRectangle(cornerRadius: 6).strokeBorder(Color.hair, lineWidth: 0.5) } }
}

private struct Listening: View {
    @Environment(AppModel.self) private var model
    var body: some View {
        if let p = model.preview {
            TimelineView(.periodic(from: .now, by: 0.5)) { _ in
                let c = (ContinuousClock.now - p.now.at).components, at = p.now.position + (p.now.phase == .playing ? Double(c.seconds) : 0)
                Text(p.now.phase == .playing ? "Preview, \(Say.clock(at))" : "Preview").small().monospacedDigit()
            }
            Button { run { await model.stopListening() } } label: { Keyed("Stop", "esc") }
        }
    }
}
#endif
