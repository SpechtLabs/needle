import AVKit
import AppCore
import OpenSubsonic
import Playback
import SwiftUI

/// The song that plays and nothing else. The room takes the colour of the sleeve's edge, so the picture seems to go on
/// past its border.
struct PlayerPage: View {
    /// The appearance outside. The page sets its own to fit the sleeve, so it can't ask for it itself.
    var isDark: Bool
    @Environment(AppModel.self) private var model
    @Environment(Place.self) private var place
    @Environment(\.accessibilityReduceMotion) private var isStill
    @Environment(\.dynamicTypeSize) private var type
    @State private var edge: Ground?
    @State private var isIdle = false
    @State private var pointer = 0
    @State private var isTall = false
    #if os(iOS)
    /// Opened like a book, and how far the right page has turned.
    @State private var isBook: Bool?
    @State private var turn = 1.0
    #endif
    @ScaledMetric(relativeTo: .body) private var grown = 100.0

    var body: some View {
        let ground = (edge ?? Grounds.of(model.currentAlbum) ?? .plain).fitting(isDark: isDark)
        GeometryReader { g in
            let size = g.size
            Group {
                if let s = model.currentSong {
                    #if os(iOS)
                    if isBook == true { book(s, size, g.safeAreaInsets, Folio.hinge(g)) } else if Folio.isOpen(size) { Color.clear } else if size.width > 600, size.height > 600 { pad(s, size) } else if size.width > size.height * 1.25 { wide(s, size) } else { tall(s, size) }
                    #else
                    if size.width > size.height * 1.25 { wide(s, size) } else { tall(s, size) }
                    #endif
                } else { nothing }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
        }
        .onGeometryChange(for: Bool.self) { $0.size.width <= $0.size.height * 1.25 } action: { isTall = $0 }
        #if os(iOS)
        .onGeometryChange(for: Bool.self) { Folio.isOpen($0.size) } action: { open in
            let wasThere = isBook != nil
            isBook = open; turn = open && wasThere && !isStill ? 0 : 1
            if turn == 0 { Task { withAnimation(Folio.motion) { turn = 1 } } }
        }
        #endif
        .overlay(alignment: .top) { controls }
        .foregroundStyle(ground.ink, ground.ink.opacity(0.8), ground.ink.opacity(0.32))
        .tint(ground.ink)
        .background { ground.color.ignoresSafeArea().movesWindow() }
        .environment(\.colorScheme, ground.isDark ? .dark : .light)
        #if os(iOS)
        .preferredColorScheme((place.playerPath.isEmpty ? ground.isDark : isDark) ? .dark : .light)
        .sheet(isPresented: Binding { place.showsQueue } set: { place.showsQueue = $0 }) { QueueSheet().preferredColorScheme(isDark ? .dark : .light) }
        .sharingSheet(isOn: place.showsPlayer)
        #else
        .ignoresSafeArea()
        .onContinuousHover { _ in pointer += 1; isIdle = false }
        // With the pointer at rest only the music is left.
        .task(id: pointer) { try? await Task.sleep(for: .seconds(3)); if !Task.isCancelled, model.isPlaying { isIdle = true; NSCursor.setHiddenUntilMouseMoves(true) } }
        .onAppear { NSApp.keyWindow?.makeFirstResponder(nil) }
        #endif
        .task(id: model.currentAlbum?.coverArt) { await look() }
        .animation(isStill ? nil : .easeInOut(duration: 0.7), value: edge)
        .accessibilityAction(.escape) { close() }
    }

    // MARK: Two shapes

    private func wide(_ s: Song, _ size: CGSize) -> some View {
        let margin = max(40, min(size.width, size.height) * 0.085), side = min(size.height - margin * 2, size.width * 0.52, size.width - margin * 3 - 300)
        return HStack(alignment: .center, spacing: margin) {
            sleeve(side)
            VStack(alignment: .leading, spacing: 0) {
                from
                Spacer(minLength: 12)
                title(s, min(size.width * 0.062, side * 0.17), lines: 4)
                Spacer(minLength: 12)
                foot(s, big: side > 560)
            }
            .frame(maxWidth: .infinity, alignment: .leading).frame(height: side)
        }
        .padding(.horizontal, margin)
    }

    #if os(iOS)
    /// Opened like a book: the sleeve on the left page, the song and what follows on the right one, nothing on the fold.
    private func book(_ s: Song, _ size: CGSize, _ insets: EdgeInsets, _ half: Double) -> some View {
        let side = min(half - Folio.gutter * 2, size.height - 120)
        return HStack(spacing: 0) {
            // It comes from where it lay on the closed phone.
            sleeve(side).scaleEffect(0.86 + 0.14 * turn).offset(y: -52 * (1 - turn)).frame(width: half).frame(maxHeight: .infinity).zIndex(1)
            VStack(alignment: .leading, spacing: 0) {
                from.frame(minHeight: 44)
                HStack(alignment: .top) { title(s, 34, lines: 2); Heart(song: s, size: 22); more(s) }.padding(.top, 10)
                SeekBar(height: 6, isStacked: true).padding(.top, 14)
                Transport(size: 32, gap: 48).frame(maxWidth: .infinity).padding(.top, 6)
                extras.padding(.top, 8)
                TouchQueue(part: .column).environment(\.rowGround, .clear).padding(.horizontal, -18).padding(.top, 4)
            }
            .padding(.horizontal, Folio.gutter).padding(.top, 14).frame(width: size.width - half).ground((edge ?? Grounds.of(model.currentAlbum) ?? .plain).fitting(isDark: isDark).color, insets).modifier(Swing(open: turn, insets: insets))
                .background { Color.clear.ground((edge ?? Grounds.of(model.currentAlbum) ?? .plain).fitting(isDark: isDark).color.mix(with: .black, by: 0.35), insets) }
        }
        .overlay(alignment: .leading) { Crease(isDark: (edge ?? Grounds.of(model.currentAlbum) ?? .plain).fitting(isDark: isDark).isDark).offset(x: half - 26) }
    }

    /// An iPad has room for the song and for what comes next: side by side when it lies, one above the other when it stands.
    private func pad(_ s: Song, _ size: CGSize) -> some View {
        let lies = size.width > size.height, margin = max(36, size.width * 0.045)
        return Group {
            if lies {
                let list = min(460, size.width * 0.36), side = min(size.height - 390, size.width - list - margin * 3)
                HStack(alignment: .top, spacing: margin) {
                    VStack(spacing: 0) {
                        Spacer(minLength: 0)
                        sleeve(side).frame(maxWidth: .infinity)
                        VStack(alignment: .leading, spacing: 0) {
                            HStack(alignment: .top) { title(s, 38, lines: 2); Heart(song: s, size: 22); more(s) }.padding(.top, 26)
                            SeekBar(height: 7, isStacked: true).padding(.top, 14)
                            Transport(size: 36, gap: 56).frame(maxWidth: .infinity).padding(.top, 10)
                            extras.padding(.top, 14)
                        }
                        .frame(width: max(side, 400))
                        Spacer(minLength: 0)
                    }
                    .frame(maxWidth: .infinity)
                    VStack(alignment: .leading, spacing: 0) { from.padding(.leading, 18).frame(minHeight: 48); TouchQueue(part: .column).environment(\.rowGround, .clear) }.frame(width: list).padding(.top, 14)
                }
                .padding(.leading, margin).padding(.trailing, margin - 18)
            } else {
                let side = size.width * 0.46
                VStack(spacing: 0) {
                    from.multilineTextAlignment(.center).frame(minHeight: 48).padding(.top, 10)
                    HStack(alignment: .top, spacing: margin) {
                        sleeve(side)
                        VStack(alignment: .leading, spacing: 0) {
                            HStack(alignment: .top) { title(s, 44, lines: 3); Heart(song: s, size: 22); more(s) }
                            Spacer(minLength: 8)
                            SeekBar(height: 7, isStacked: true)
                            Transport(size: 32, gap: 40).frame(maxWidth: .infinity).padding(.top, 10)
                            extras.padding(.top, 14)
                        }
                        .frame(height: side)
                    }
                    .padding(.horizontal, margin).padding(.top, 14)
                    TouchQueue(part: .column).environment(\.rowGround, .clear).padding(.horizontal, margin - 18).padding(.top, 18)
                }
            }
        }
    }
    #endif

    /// Shuffle, repeat and where the sound goes, and what it is.
    private var extras: some View { extras(queue: false) }
    private func extras(queue: Bool) -> some View {
        HStack(spacing: 0) {
            SoundLine().font(.footnote).frame(maxWidth: .infinity, alignment: .leading)
            if queue { Button("Queue", systemImage: "list.bullet") { place.open(.upNext) }.modifier(Switched(isOn: false)) }
            Button("Shuffle", systemImage: "shuffle") { run { await model.setShuffled(!model.queue.isShuffled) } }.modifier(Switched(isOn: model.queue.isShuffled))
            Button("Repeat", systemImage: model.now.repeat == .one ? "repeat.1" : "repeat") { run { await model.setRepeat(model.now.repeat == .off ? .all : model.now.repeat == .all ? .one : .off) } }.modifier(Switched(isOn: model.now.repeat != .off))
            if model.controlled == nil { DeviceButton(side: 44, size: 17); OutputPicker(ink: (edge ?? Grounds.of(model.currentAlbum) ?? .plain).fitting(isDark: isDark).ink, side: 44) }
        }
        .frame(minHeight: 44)
    }

    /// The song after this one. Opens the queue.
    private var nextUp: some View {
        Button { place.open(.upNext) } label: {
            HStack(spacing: 12) {
                if let e = model.queue.upcoming.first, let n = model.catalogue.song(e.songID) {
                    Thumb(album: model.album(of: n))
                    VStack(alignment: .leading, spacing: 1) { Text("Next").font(.footnote).foregroundStyle(.secondary); Text(n.title).font(.subheadline.weight(.semibold)).lineLimit(1) }
                } else { Text("Nothing after this").font(.subheadline).padding(.leading, 6) }
                Spacer(minLength: 0)
                if !model.queue.added.isEmpty, !type.isAccessibilitySize { Text("\(model.queue.added.count) queued").font(.footnote).foregroundStyle(.secondary).lineLimit(1) }
                Image(systemName: "list.bullet").font(.system(size: 17, weight: .medium)).frame(width: 32)
            }
            .padding(8).frame(minHeight: 62).background((edge ?? Grounds.of(model.currentAlbum) ?? .plain).fitting(isDark: isDark).ink.opacity(0.1), in: .rect(cornerRadius: 11)).contentShape(.rect)
        }
        .buttonStyle(.plain).accessibilityElement(children: .ignore)
        .accessibilityLabel(model.queue.upcoming.first.flatMap { model.catalogue.song($0.songID) }.map { "Next: \($0.title)" } ?? "Nothing after this").accessibilityHint("Opens the queue").accessibilityAddTraits(.isButton)
    }

    /// For one hand: the sleeve as wide as it goes, and what the thumb needs in the lower half, in the middle.
    private func tall(_ s: Song, _ size: CGSize) -> some View {
        let isBig = size.width > 600, margin = isBig ? max(48, size.width * 0.1) : 24.0, isShort = size.height < 700
        // Whatever the text and the buttons leave.
        let side = isBig ? min(size.width - margin * 2, size.height * 0.6) : min(size.width - margin * 2, size.height * 0.5, max(150, size.height - (isShort ? 318 : 400) * (0.6 + 0.4 * grown / 100)))
        return VStack(spacing: 0) {
            from.font(.subheadline).multilineTextAlignment(.center).lineLimit(1).frame(maxWidth: .infinity, minHeight: 44).padding(.top, 10).padding(.horizontal, 48)
            Spacer(minLength: 10)
            sleeve(side)
            Spacer(minLength: 16)
            HStack(spacing: 8) { title(s, isBig ? 60 : 34, lines: 2); Heart(song: s, size: 24).padding(.trailing, -8) }
            Spacer(minLength: 14)
            SeekBar(height: isBig ? 8 : 6, isStacked: true)
            Spacer(minLength: 12)
            Transport(size: isBig ? 46 : 34, gap: isBig ? 72 : 48).frame(maxWidth: .infinity)
            Spacer(minLength: 16)
            if !isShort { nextUp }
            extras(queue: isShort).padding(.top, 4)
        }
        .padding(.horizontal, margin).padding(.bottom, isBig ? 28 : 10)
        .overlay(alignment: .topTrailing) { more(s).padding(12) }.dynamicTypeSize(...DynamicTypeSize.accessibility1)
    }

    private func sleeve(_ side: Double) -> some View {
        Cover(album: model.currentAlbum, size: .full).frame(width: side, height: side)
            .id(model.currentAlbum?.id).transition(.opacity)
            .gesture(DragGesture(minimumDistance: 40).onEnded { d in
                guard abs(d.translation.width) > abs(d.translation.height) else { return }
                run { if d.translation.width < 0 { await model.next() } else { await model.previous() } }
            })
    }

    @ViewBuilder private var from: some View {
        if model.preview != nil, model.controlled == nil { Text("Paused for the preview").foregroundStyle(.secondary) } else if let q = model.queue.source {
            Button { place.open(q.page) } label: {
                VStack(alignment: isTall ? .center : .leading, spacing: 1) { Text(model.queue.current?.isAdded == true ? "From your queue, then back to" : "Playing from").opacity(0.8); Text(q.title).fontWeight(.semibold) }.contentShape(.rect)
            }
            .buttonStyle(.plain).disabled(q.page == .songs && place.isPhone)
        }
    }

    private func title(_ s: Song, _ size: Double, lines: Int) -> some View {
        VStack(alignment: .leading, spacing: size * 0.12) {
            Text(s.title).headline(size).lineLimit(lines).minimumScaleFactor(0.45).lineSpacing(-size * 0.06).accessibilityAddTraits(.isHeader).accessibilityIdentifier("title")
            Button(s.artist ?? "") { if let id = model.artistID(s) { place.open(.artist(id)) } }.font(size < 50 ? .title3 : .system(size: size * 0.34)).lineLimit(2)
            if let a = model.currentAlbum, a.name != s.title {
                Button(a.name + (a.year.map { ", \($0)" } ?? "")) { place.open(.album(a.id)) }.font(size < 50 ? .subheadline : .system(size: size * 0.24)).foregroundStyle(.secondary).lineLimit(1)
            }
        }
        .buttonStyle(.plain).multilineTextAlignment(.leading).frame(maxWidth: .infinity, alignment: .leading)
    }

    private func foot(_ s: Song, big: Bool) -> some View {
        VStack(alignment: .leading, spacing: big ? 18 : 12) {
            SeekBar(height: big ? 6 : 5)
            HStack(spacing: 0) {
                Transport(size: big ? 28 : 24, gap: big ? 40 : 34)
                Spacer(minLength: 12)
                SoundControls(ink: (edge ?? Grounds.of(model.currentAlbum) ?? .plain).fitting(isDark: isDark).ink, width: big ? 110 : 84, isNamedBelow: true)
                Heart(song: s, size: 18)
                more(s)
            }
            #if os(iOS) && !targetEnvironment(simulator)
            if model.controlled == nil { DeviceVolume(ink: (edge ?? Grounds.of(model.currentAlbum) ?? .plain).fitting(isDark: isDark).ink).frame(height: 28) }
            #endif
            VStack(alignment: .leading, spacing: 5) { next; SoundLine() }.font(.callout)
        }
    }

    private func more(_ s: Song) -> some View {
        Menu {
            SongMenu(songs: [s], isOn: true)
            Divider()
            Toggle("Shuffle", isOn: Binding { model.queue.isShuffled } set: { on in run { await model.setShuffled(on) } })
            Picker("Repeat", selection: Binding { model.now.repeat } set: { m in run { await model.setRepeat(m) } }) { Text("Off").tag(Player.Repeat.off); Text("Playlist or Album").tag(Player.Repeat.all); Text("One Song").tag(Player.Repeat.one) }.pickerStyle(.menu)
        } label: { Image(systemName: "ellipsis").font(.system(size: 18, weight: .medium)).frame(width: 40, height: 40).contentShape(.rect) }
            .menuStyle(.button).buttonStyle(.plain).menuIndicator(.hidden).accessibilityLabel("More")
    }

    private var next: some View {
        Button { place.open(.upNext) } label: {
            HStack(spacing: 6) {
                Image(systemName: "list.bullet")
                if let e = model.queue.upcoming.first, let n = model.catalogue.song(e.songID) { Text("Next: \(Text(n.title).fontWeight(.semibold))").lineLimit(1) } else { Text("Nothing after this") }
            }
            .contentShape(.rect)
        }
        .buttonStyle(.plain).accessibilityHint("Opens the queue")
    }

    private var nothing: some View {
        VStack(spacing: 8) { Text("Nothing is playing").headline(34); Text("Pick a playlist, or look up a song.").foregroundStyle(.secondary) }
    }

    private var controls: some View {
        HStack(spacing: 4) {
            #if os(macOS)
            Spacer()
            Button("Full Screen", systemImage: "arrow.up.left.and.arrow.down.right") { NSApp.keyWindow?.toggleFullScreen(nil) }.help("Full screen (⌃⌘F)")
            #endif
            Button("Close", systemImage: closeSymbol, action: close).help("Close (esc)").onEscape { if place.showsQueue { return false }; close(); return true }
            #if os(iOS)
            Spacer()
            #endif
        }
        .labelStyle(.iconOnly).buttonStyle(CornerButton()).padding(12).opacity(isIdle ? 0 : 1).animation(.easeOut(duration: 0.4), value: isIdle)
    }
    private var closeSymbol: String {
        #if os(macOS)
        "xmark"
        #else
        "chevron.down"
        #endif
    }

    private func close() {
        #if os(macOS)
        if place.filledScreen, let w = NSApp.keyWindow, w.styleMask.contains(.fullScreen) { w.toggleFullScreen(nil) }
        place.filledScreen = false
        #endif
        place.showsPlayer = false
    }

    #if os(macOS)
    /// Opens the player and gives it the whole screen. Closing it gives the window its old size back.
    static func fillScreen(_ place: Place) {
        guard let w = NSApp.keyWindow ?? NSApp.windows.first(where: { $0.isVisible && $0.styleMask.contains(.resizable) }) else { return }
        place.showsPlayer = true
        if !w.styleMask.contains(.fullScreen) { place.filledScreen = true; w.toggleFullScreen(nil) }
    }
    #endif

    private func look() async {
        guard let id = model.currentAlbum?.coverArt else { edge = nil; return }
        var i = Pictures.shared[id, .small] ?? Pictures.shared[id, .full]
        if i == nil { i = await model.picture(id, .small) }
        if !Task.isCancelled { edge = i.flatMap(Ground.init); Grounds.known[id] = edge }
    }
}

struct Switched: ViewModifier {
    var isOn: Bool
    @ScaledMetric(relativeTo: .body) private var size = 17.0
    func body(content: Content) -> some View {
        content.labelStyle(.iconOnly).font(.system(size: min(26, size), weight: .semibold)).buttonStyle(.plain).frame(width: 44, height: 44).contentShape(.rect)
            .opacity(isOn ? 1 : 0.6).background { if isOn { Circle().fill(.primary.opacity(0.2)).padding(3) } }.accessibilityAddTraits(isOn ? .isSelected : [])
    }
}
private struct CornerButton: ButtonStyle {
    func makeBody(configuration c: Configuration) -> some View { c.label.font(.system(size: 15, weight: .semibold)).frame(width: 40, height: 40).contentShape(.rect).opacity(c.isPressed ? 0.5 : 0.8) }
}

/// What the sound is, and on demand every step from the file to the output.
struct SoundLine: View {
    @Environment(AppModel.self) private var model
    @State private var isOpen = false
    var body: some View {
        if model.controlled != nil { DeviceButton(isNamed: true).foregroundStyle(.secondary) }
        if let p = model.soundPath {
            Button { isOpen = true } label: {
                ViewThatFits(in: .horizontal) { Text(p.line + (p.isCopyChanged ? "" : ", as it is on the server")).lineLimit(1); Text(p.line).lineLimit(1); Text(p.line).lineLimit(3) }.multilineTextAlignment(.leading).contentShape(.rect)
            }
                .buttonStyle(.plain).foregroundStyle(.secondary)
                .popover(isPresented: $isOpen) {
                    VStack(alignment: .leading, spacing: 12) {
                        ForEach(p.steps, id: \.title) { s in
                            VStack(alignment: .leading, spacing: 1) { Text(s.title).font(.caption).foregroundStyle(.secondary); Text(s.text).fontWeight(.medium); if let n = s.note { Text(n).font(.callout).foregroundStyle(.secondary) } }
                        }
                    }
                    .foregroundStyle(Color.primary, Color.secondary).fixedSize(horizontal: false, vertical: true).frame(width: 260, alignment: .leading).padding(16).presentationCompactAdaptation(.popover)
                }
        }
    }
}

private extension View {
    /// Caught before a text field behind the player or a faded button can miss it. A popover keeps its own Escape.
    func onEscape(_ act: @escaping @MainActor () -> Bool) -> some View {
        #if os(macOS)
        modifier(Escape(act: act))
        #else
        keyboardShortcut(.cancelAction)
        #endif
    }
    /// Without a title bar, the page itself is what the window is dragged by.
    func movesWindow() -> some View {
        #if os(macOS)
        gesture(WindowDragGesture())
        #else
        self
        #endif
    }
}

#if os(macOS)
private struct Escape: ViewModifier {
    var act: @MainActor () -> Bool
    @State private var monitor: Any?
    func body(content: Content) -> some View {
        content.onAppear {
            guard monitor == nil else { return }
            monitor = NSEvent.addLocalMonitorForEvents(matching: .keyDown) { e in
                let isOurs = MainActor.assumeIsolated { e.keyCode == 53 && e.window?.sheetParent == nil && e.window?.parent == nil && act() }
                return isOurs ? nil : e
            }
        }
        .onDisappear { if let monitor { NSEvent.removeMonitor(monitor) }; monitor = nil }
    }
}
#endif

extension QueueSource {
    var page: Page { switch kind { case .playlist: .playlist(id); case .album: .album(id); case .artist: .artist(id); case .songs: Draft.id(of: id).map { .draft($0) } ?? (id == "favorites" ? .favorites : id == "picks" ? .home : id == "downloaded" ? .downloaded : .songs) } }
}
