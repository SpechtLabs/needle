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
    @State private var edge: Ground?
    @State private var isIdle = false
    @State private var pointer = 0
    @State private var isTall = false

    var body: some View {
        let ground = (edge ?? .plain).fitting(isDark: isDark)
        GeometryReader { g in
            let size = g.size
            Group {
                if let s = model.currentSong { if size.width > size.height * 1.25 { wide(s, size) } else { tall(s, size) } } else { nothing }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
        }
        .onGeometryChange(for: Bool.self) { $0.size.width <= $0.size.height * 1.25 } action: { isTall = $0 }
        .overlay(alignment: .top) { controls }
        .foregroundStyle(ground.ink, ground.ink.opacity(0.8), ground.ink.opacity(0.32))
        .tint(ground.ink)
        .background { ground.color.ignoresSafeArea().movesWindow() }
        .environment(\.colorScheme, ground.isDark ? .dark : .light)
        #if os(iOS)
        .preferredColorScheme(ground.isDark ? .dark : .light)
        .sheet(isPresented: Binding { place.showsQueue } set: { place.showsQueue = $0 }) { QueueSheet().preferredColorScheme(isDark ? .dark : .light) }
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

    private func tall(_ s: Song, _ size: CGSize) -> some View {
        let width = min(size.width, 820), margin = max(24, width * 0.07), side = min(width - margin * 2, size.height * 0.52)
        return VStack(alignment: .leading, spacing: 0) {
            // Beside the close button, which stands in the corner.
            from.multilineTextAlignment(.center).frame(maxWidth: .infinity).padding(.top, 12).padding(.horizontal, 44)
            Spacer(minLength: 12)
            sleeve(side).frame(maxWidth: .infinity)
            Spacer(minLength: 14)
            title(s, min(56, max(32, width * 0.085)), lines: 2)
            Spacer(minLength: 12)
            foot(s, big: size.width > 600)
        }
        .padding(.horizontal, margin).padding(.bottom, 12).frame(width: width)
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
        if model.preview != nil { Text("Paused while you listen").foregroundStyle(.secondary) } else if let q = model.queue.source {
            Button { place.open(q.page) } label: {
                VStack(alignment: isTall ? .center : .leading, spacing: 1) { Text(model.queue.current?.isAdded == true ? "From your queue, then back to" : "Playing from").opacity(0.8); Text(q.title).fontWeight(.semibold) }.contentShape(.rect)
            }
            .buttonStyle(.plain).disabled(q.page == .songs && place.isPhone)
        }
    }

    private func title(_ s: Song, _ size: Double, lines: Int) -> some View {
        VStack(alignment: .leading, spacing: size * 0.12) {
            Text(s.title).font(.system(size: size, weight: .bold).width(.condensed)).lineLimit(lines).minimumScaleFactor(0.45).lineSpacing(-size * 0.06).accessibilityAddTraits(.isHeader)
            Button(s.artist ?? "") { if let id = model.artistID(s) { place.open(.artist(id)) } }.font(.system(size: max(17, size * 0.34))).lineLimit(2)
            if let a = model.currentAlbum, a.name != s.title {
                Button(a.name + (a.year.map { ", \($0)" } ?? "")) { place.open(.album(a.id)) }.font(.system(size: max(15, size * 0.24))).foregroundStyle(.secondary).lineLimit(1)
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
                RoutePicker(ink: (edge ?? .plain).fitting(isDark: isDark).ink).frame(width: 40, height: 40).accessibilityLabel("Output")
                Menu {
                    SongMenu(songs: [s])
                    Divider()
                    Toggle("Shuffle", isOn: Binding { model.queue.isShuffled } set: { on in run { await model.setShuffled(on) } })
                    Picker("Repeat", selection: Binding { model.now.repeat } set: { m in run { await model.setRepeat(m) } }) { Text("Off").tag(Player.Repeat.off); Text("Playlist or Album").tag(Player.Repeat.all); Text("One Song").tag(Player.Repeat.one) }.pickerStyle(.menu)
                } label: { Image(systemName: "ellipsis").font(.system(size: 18, weight: .medium)).frame(width: 40, height: 40).contentShape(.rect) }
                    .menuStyle(.button).buttonStyle(.plain).menuIndicator(.hidden).accessibilityLabel("More")
            }
            VStack(alignment: .leading, spacing: 5) { next; SoundLine() }.font(.callout)
        }
    }

    private var next: some View {
        Button { place.open(.upNext) } label: {
            HStack(spacing: 6) {
                Image(systemName: "list.bullet")
                if let e = model.queue.upcoming.first, let n = model.catalogue.song(e.songID) { Text("Next: \(Text(n.title).fontWeight(.semibold))").lineLimit(1) } else { Text("Nothing after this") }
            }
            .contentShape(.rect)
        }
        .buttonStyle(.plain).accessibilityHint("Opens Up next")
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
        var i = Pictures.shared[id, .small]
        if i == nil { i = await model.picture(id, .small) }
        if !Task.isCancelled { edge = i.flatMap(Ground.init) }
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
        if let p = model.soundPath {
            Button { isOpen = true } label: { Text(p.line + (p.isCopyChanged ? "" : ", as it is on the server")).multilineTextAlignment(.leading).contentShape(.rect) }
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

/// The colour a sleeve has along its edge, and an ink that can be read on it.
struct Ground: Equatable {
    var r: Double, g: Double, b: Double
    static let plain = Ground(r: 0.5, g: 0.5, b: 0.5)

    init(r: Double, g: Double, b: Double) { self.r = r; self.g = g; self.b = b }

    /// The most common colour along the border, averaged over what's close to it.
    init?(_ image: CGImage) {
        let n = 40
        var px = [UInt8](repeating: 0, count: n * n * 4)
        let drawn = px.withUnsafeMutableBytes { p -> Bool in
            guard let c = CGContext(data: p.baseAddress, width: n, height: n, bitsPerComponent: 8, bytesPerRow: n * 4, space: CGColorSpace(name: CGColorSpace.sRGB)!, bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue) else { return false }
            c.interpolationQuality = .medium; c.draw(image, in: CGRect(x: 0, y: 0, width: n, height: n)); return true
        }
        guard drawn else { return nil }
        var bins: [Int: (n: Int, r: Int, g: Int, b: Int)] = [:]
        for y in 0..<n { for x in 0..<n where x < 3 || y < 3 || x >= n - 3 || y >= n - 3 {
            let i = (y * n + x) * 4, r = Int(px[i]), g = Int(px[i + 1]), b = Int(px[i + 2])
            let old = bins[r / 40 * 100 + g / 40 * 10 + b / 40] ?? (0, 0, 0, 0)
            bins[r / 40 * 100 + g / 40 * 10 + b / 40] = (old.n + 1, old.r + r, old.g + g, old.b + b)
        } }
        guard let top = bins.values.max(by: { ($0.n, $0.r) < ($1.n, $1.r) }) else { return nil }
        let k = Double(top.n) * 255
        self.init(r: Double(top.r) / k, g: Double(top.g) / k, b: Double(top.b) / k)
    }

    private var light: Double {
        func l(_ v: Double) -> Double { v <= 0.04045 ? v / 12.92 : pow((v + 0.055) / 1.055, 2.4) }
        return 0.2126 * l(r) + 0.7152 * l(g) + 0.0722 * l(b)
    }
    var isDark: Bool { light < 0.18 }
    var color: Color { Color(.sRGB, red: r, green: g, blue: b) }
    var ink: Color { isDark ? .white : Color(.sRGB, white: 0.06) }
    /// Against its own ink, as WCAG counts it.
    private var contrast: Double { isDark ? 1.05 / (light + 0.05) : (light + 0.05) / 0.053 }

    /// In a dark room a bright sleeve doesn't light it up: the colour stays and gets deep. And text is always readable.
    func fitting(isDark dark: Bool) -> Ground {
        var c = self
        if dark {
            let top = max(r, g, b), low = min(r, g, b), colour = top > 0 ? (top - low) / top : 0, goal = min(top, 0.11 + 0.17 * colour)
            if top > 0 { let f = goal / top; c = Ground(r: r * f, g: g * f, b: b * f) }
        }
        let to = c.isDark ? 0.0 : 1.0
        for _ in 0..<20 where c.contrast < 5.5 { c = Ground(r: c.r + (to - c.r) * 0.06, g: c.g + (to - c.g) * 0.06, b: c.b + (to - c.b) * 0.06) }
        return c
    }
}

extension QueueSource {
    var page: Page { switch kind { case .playlist: .playlist(id); case .album: .album(id); case .artist: .artist(id); case .songs: .songs } }
}

/// Where the sound goes: the system's own button for AirPlay and other outputs.
#if os(macOS)
struct RoutePicker: NSViewRepresentable {
    var ink: Color
    func makeNSView(context: Context) -> AVRoutePickerView { let v = AVRoutePickerView(); v.isRoutePickerButtonBordered = false; return v }
    func updateNSView(_ v: AVRoutePickerView, context: Context) { for s in [AVRoutePickerView.ButtonState.normal, .normalHighlighted, .active, .activeHighlighted] { v.setRoutePickerButtonColor(NSColor(ink), for: s) } }
}
#else
struct RoutePicker: UIViewRepresentable {
    var ink: Color
    func makeUIView(context: Context) -> AVRoutePickerView { let v = AVRoutePickerView(); v.prioritizesVideoDevices = false; return v }
    func updateUIView(_ v: AVRoutePickerView, context: Context) { v.tintColor = UIColor(ink); v.activeTintColor = UIColor(ink) }
}
#endif
