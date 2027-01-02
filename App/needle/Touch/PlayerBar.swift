#if os(iOS)
import AppCore
import OpenSubsonic
import SwiftUI

// The song that plays, above the tabs. Scrolling down a page folds the tabs into two buttons, and the bar drops into the room
// between them. Paused, it can be pulled down and is gone until something plays; Home keeps the song. The queue stays as it is.

/// Where the tabs are right now, in the window. The system folds and unfolds them and says so nowhere.
@Observable final class TabRow {
    /// Where a page ends above them, or at the foot of the screen where they stand at the side.
    var foot: Double?
    /// The room between the two buttons, while they're folded.
    var gap: CGRect?
    var hasKeyboard = false
    /// The bar above the tabs, as high as its text makes it.
    var height = 58.0
}

/// Looks at the tab bar. Of the parts it consists of, it shows the wide ones or the small ones. If that's different one day,
/// nothing counts as folded and the bar stays above the tabs.
struct TabWatch: UIViewRepresentable {
    var row: TabRow
    func makeUIView(context: Context) -> Watcher { Watcher(row) }
    func updateUIView(_ v: Watcher, context: Context) { v.look() }

    final class Watcher: UIView {
        private let row: TabRow
        private weak var bar: UITabBar?
        private var parts: [UIView] = []
        private var seeing: [NSKeyValueObservation] = []
        private var isDue = false
        init(_ row: TabRow) { self.row = row; super.init(frame: .zero); isUserInteractionEnabled = false }
        required init?(coder: NSCoder) { fatalError("not from a file") }
        override func didMoveToWindow() { super.didMoveToWindow(); look() }
        override func layoutSubviews() {
            super.layoutSubviews(); look()
            // After a turn the tabs find their place last.
            Task { try? await Task.sleep(for: .milliseconds(400)); look() }
        }
        /// Several parts change at once, so one look follows all of them.
        func look() {
            guard !isDue else { return }
            isDue = true
            Task { isDue = false; read() }
        }
        private static func find(_ v: UIView) -> UITabBar? { (v as? UITabBar) ?? v.subviews.lazy.compactMap(find).first }
        private func read() {
            guard let window else { return }
            if bar?.window !== window { bar = Self.find(window) }
            guard let bar else { return }
            let now = bar.subviews + bar.subviews.flatMap(\.subviews)
            if now != parts {
                parts = now
                seeing = now.flatMap { v in [v.observe(\.isHidden) { [weak self] _, _ in MainActor.assumeIsolated { self?.look() } }, v.observe(\.center) { [weak self] _, _ in MainActor.assumeIsolated { self?.look() } }] }
            }
            // A part may hold a large and a small form of the same button.
            let forms = bar.subviews.map { v in (v.isHidden ? [] : v.subviews.contains(where: \.isHidden) ? v.subviews.filter { !$0.isHidden } : [v]).filter { $0.alpha > 0 && $0.bounds.width > 0 }.map { $0.convert($0.bounds, to: window) } }
            let seen = forms.flatMap(\.self).sorted { $0.minX < $1.minX }, widest = bar.subviews.map(\.bounds.width).max() ?? 0
            guard let first = seen.first, let last = seen.last else { return }
            let isFolded = seen.count == 2 && seen.allSatisfy { $0.width < widest * 0.6 } && last.minX - first.maxX > 150
            let gap = isFolded ? CGRect(x: first.maxX, y: first.minY, width: last.minX - first.maxX, height: first.height) : nil
            guard gap != row.gap else { return }
            withAnimation(UIAccessibility.isReduceMotionEnabled ? .easeOut(duration: 0.2) : .spring(duration: 0.4, bounce: 0.12)) { row.gap = gap }
        }
    }
}

/// One bar for all the tabs, above them or between them.
struct PlayerBar: View {
    var space: Namespace.ID
    var row: TabRow
    var isShown: Bool
    @Environment(Place.self) private var place
    @Environment(\.isCovered) private var isCovered
    var body: some View {
        GeometryReader { g in
            let f = g.frame(in: .global), gap = row.gap?.insetBy(dx: 8, dy: 0)
            let foot = gap.map { $0.maxY - f.minY } ?? (row.foot.map { $0 - f.minY } ?? g.size.height) - 8
            ZStack(alignment: .bottom) {
                if isShown {
                    MiniPlayer(space: space, isFolded: gap != nil, isCovered: isCovered)
                        .onGeometryChange(for: Double.self) { $0.size.height } action: { if row.gap == nil { row.height = $0 } }
                        .modifier(PullAway()).transition(.move(edge: .bottom).combined(with: .opacity))
                }
            }
            .frame(width: max(0, gap?.width ?? g.size.width - 42)).frame(height: max(0, foot), alignment: .bottom).offset(x: gap.map { $0.minX - f.minX } ?? 21)
        }
        .ignoresSafeArea(.keyboard).animation(.snappy, value: isShown).sensoryFeedback(.impact(weight: .light), trigger: place.isAway) { _, away in away }
    }
}

/// Lets a page end above the bar, and its rows fade out behind it instead of being cut.
struct RoomForBar: ViewModifier {
    var row: TabRow
    var isShown: Bool
    func body(content: Content) -> some View {
        // The room stays when the bar folds: taking it away would move the end of a list under the finger.
        let room = isShown ? row.height + 8 : 0, isFolded = row.gap != nil
        content.safeAreaInset(edge: .bottom, spacing: 0) {
            VStack(spacing: 0) {
                Toast().offset(y: isFolded ? room : 0)
                Color.clear.frame(height: room).allowsHitTesting(false).onGeometryChange(for: Double.self) { $0.frame(in: .global).maxY } action: { if !row.hasKeyboard { row.foot = $0 } }
            }
            .frame(maxWidth: .infinity)
            .background(alignment: .bottom) {
                LinearGradient(stops: [.init(color: .page.opacity(0), location: 0), .init(color: .page.opacity(0.92), location: 0.35), .init(color: .page, location: 1)], startPoint: .top, endPoint: .bottom)
                    .frame(height: room + 28).padding(.bottom, 120).background(alignment: .bottom) { Color.page.frame(height: 120) }.padding(.bottom, -120).opacity(isShown && !isFolded ? 1 : 0).allowsHitTesting(false)
            }
        }
    }
}

/// Pulled down, the bar goes, as long as nothing plays. While something does, it gives a little and comes back.
struct PullAway: ViewModifier {
    /// Where the finger is, for a bar that is only held by a part of it.
    var moves: Binding<Double>?
    @Environment(Place.self) private var place
    @State private var own = 0.0
    @GestureState private var isHeld = false
    private var pull: Double { moves?.wrappedValue ?? own }
    private func set(_ d: Double) { if let moves { moves.wrappedValue = d } else { own = d } }
    func body(content: Content) -> some View {
        content
            .offset(y: moves == nil ? own : 0).opacity(moves == nil ? 1 - min(0.6, own / 140) : 1)
            .contextMenu { if place.canPutAway { Button("Put Away", systemImage: "chevron.down") { place.putAway() } } }
            .highPriorityGesture(DragGesture(minimumDistance: 12, coordinateSpace: .global)
                .updating($isHeld) { _, held, _ in held = true }
                .onChanged { let d = max(0, $0.translation.height); set(place.canPutAway ? d : 12 * (1 - exp(-d / 50))) }
                .onEnded { e in
                    guard max(e.translation.height, e.predictedEndTranslation.height * 0.6) > 44, e.translation.height > abs(e.translation.width) else { return }
                    if place.canPutAway {
                        place.putAway()
                        // What is held may be gone before it can say that it was let go.
                        withAnimation(.snappy) { set(0) }
                    } else { place.say("It stays while music plays") }
                })
            .onChange(of: isHeld) { _, held in if !held { withAnimation(.snappy) { set(0) } } }
    }
}

/// On Home, what was put away: where it was, one tap from going on.
struct PutAway: View {
    @Environment(AppModel.self) private var model
    @Environment(Place.self) private var place
    @Environment(\.hasColumn) private var hasColumn
    var body: some View {
        if place.isAway, !hasColumn, !model.isPlaying, model.preview == nil {
            HStack(spacing: 12) {
                if let s = model.currentSong {
                    Button { place.showsPlayer = true } label: {
                        HStack(spacing: 12) {
                            Cover(album: model.album(of: s)).frame(width: 52, height: 52).clipShape(.rect(cornerRadius: 8, style: .continuous))
                            VStack(alignment: .leading, spacing: 1) {
                                Text(s.title).fontWeight(.semibold)
                                Text("Paused · \(model.controlled?.name ?? s.artist ?? "")").font(.subheadline).foregroundStyle(.secondary)
                            }
                            .lineLimit(1)
                            Spacer(minLength: 0)
                        }
                        .contentShape(.rect)
                    }
                    .buttonStyle(.plain).accessibilityElement(children: .combine).accessibilityHint("Opens Now Playing").accessibilityIdentifier("put-away")
                    Button("Go On", systemImage: "play.fill") { run { await model.toggle() } }.labelStyle(.iconOnly).buttonStyle(.plain).font(.body).frame(width: 44, height: 44).background(Color.fill, in: .circle).contentShape(.circle)
                } else {
                    Text("Nothing is playing").foregroundStyle(.secondary); Spacer(minLength: 0)
                    DeviceButton(side: 44, size: 17)
                }
            }
            .padding(8).padding(.trailing, 4).frame(minHeight: 68).background(Color.side, in: .rect(cornerRadius: 16, style: .continuous))
            .padding(.horizontal, Fit.side).padding(.top, 4).padding(.bottom, 14).transition(.opacity)
        }
    }
}

/// What plays. A tap opens the player.
struct MiniPlayer: View {
    var space: Namespace.ID
    /// Between the two buttons the tabs have become. There's room for the song and one button.
    var isFolded = false
    /// Under the player it's still there, and nobody should find two of each button.
    var isCovered = false
    @Environment(\.colorScheme) private var scheme
    @Environment(AppModel.self) private var model
    @Environment(Place.self) private var place
    @State private var edge: Ground?
    /// The cover lies this far inside, and its corners run parallel to the bar's.
    private static let gap = 6.0
    private var corner: Double { isFolded ? 14 : 16 }
    private var side: Double { isFolded ? 36 : 46 }
    private var least: Double { isFolded ? 48 : 58 }
    private var shape: RoundedRectangle { RoundedRectangle(cornerRadius: corner, style: .continuous) }

    var body: some View {
        Group { if let d = model.elsewhere, d.id != place.ignored, model.preview == nil { other(d) } else { own } }
            .onChange(of: model.elsewhere?.id) { _, id in if id == nil { place.ignored = nil } }
    }

    /// It plays somewhere else. One tap and it's controlled from here.
    private func other(_ d: Device) -> some View {
        HStack(spacing: 10) {
            Button { run { await model.control(d) } } label: {
                HStack(spacing: 10) {
                    Image(systemName: d.symbol).font(.system(size: 18)).frame(width: 34)
                    VStack(alignment: .leading, spacing: 0) { Text(d.now?.title ?? "").font(.subheadline.weight(.semibold)); Text("Plays \(d.place)").font(.caption).foregroundStyle(.secondary) }.lineLimit(1)
                    Spacer(minLength: 0)
                    if !isFolded { Text("Control").font(.subheadline.weight(.semibold)).padding(.horizontal, 12).frame(height: 32).background(Color.fill, in: .capsule) }
                }
                .contentShape(.rect)
            }
            .accessibilityLabel("Control \(d.name), which plays \(d.now?.title ?? "")").accessibilityIdentifier("elsewhere")
            Button("Not Now", systemImage: "xmark") { withAnimation(.snappy) { place.ignored = d.id } }.labelStyle(.iconOnly).font(.system(size: 13, weight: .semibold)).frame(width: 32, height: 40).contentShape(.rect)
        }
        .buttonStyle(.plain).padding(.leading, 12).padding(.trailing, 8).frame(maxWidth: .infinity, minHeight: least).background(Color.side, in: shape).overlay { shape.strokeBorder(Color.primary.opacity(0.18)).allowsHitTesting(false) }
        .dynamicTypeSize(...DynamicTypeSize.xxxLarge)
    }

    private func second(_ s: Song) -> Text {
        if model.preview != nil { return Text(model.controlled == nil ? "Preview, your music waits" : "Preview") }
        return model.controlled.map { Text("\(Image(systemName: $0.symbol)) \($0.name)") } ?? Text(s.artist ?? "")
    }
    @ViewBuilder private var own: some View {
        let known = edge ?? Grounds.of((model.preview?.song).flatMap(model.album) ?? model.currentAlbum), g = (known ?? .plain).fitting(isDark: scheme == .dark)
        HStack(spacing: 10) {
            Button { place.playerPath = []; place.showsPlayer = true } label: {
                HStack(spacing: 10) {
                    if let s = model.preview?.song ?? model.currentSong {
                        Cover(album: model.album(of: s)).frame(width: side, height: side).clipShape(.rect(cornerRadius: corner - Self.gap, style: .continuous)).matchedTransitionSource(id: "sleeve", in: space)
                        VStack(alignment: .leading, spacing: 0) { Text(s.title).font(.subheadline.weight(.semibold)); second(s).font(.caption).foregroundStyle(.secondary) }.lineLimit(1)
                    } else if let d = model.controlled { Image(systemName: d.symbol).font(.system(size: 18)).frame(width: 34); Text("Nothing is on \(d.place)").font(.subheadline) } else { Text("Nothing is playing").foregroundStyle(.secondary) }
                    Spacer(minLength: 0)
                }
                .contentShape(.rect)
            }
            .buttonStyle(.plain).accessibilityHint("Opens Now Playing").accessibilityIdentifier("mini").accessibilityActions { if place.canPutAway { Button("Put Away") { place.putAway() } } }
            if model.preview == nil, model.currentSong == nil, model.controlled != nil || !model.devices.isEmpty { DeviceButton(side: 40, size: 16) }
            else if model.preview != nil { Button("Stop") { run { await model.stopListening() } }.font(.subheadline.weight(.semibold)).buttonStyle(.plain).frame(minHeight: 40) } else {
                Button(model.isPlaying ? "Pause" : "Play", systemImage: model.isPlaying ? "pause.fill" : "play.fill") { run { await model.toggle() } }.frame(width: 40, height: 40).contentShape(.rect)
                if !isFolded { Button("Next Song", systemImage: "forward.fill") { run { await model.next() } }.frame(width: 40, height: 40).contentShape(.rect).transition(.opacity) }
            }
        }
        .accessibilityHidden(isCovered)
        .labelStyle(.iconOnly).buttonStyle(.plain).disabled(model.currentSong == nil && model.preview == nil && model.controlled == nil && model.devices.isEmpty).padding(.leading, Self.gap).padding(.trailing, 8)
        // In the colour of the sleeve and solid: through glass the list behind would mix with the names.
        .foregroundStyle(known == nil ? Color.primary : g.ink, (known == nil ? Color.primary : g.ink).opacity(0.75)).frame(maxWidth: .infinity, minHeight: least).background(known == nil ? Color.side : g.color, in: shape)
        // The colour of a dark sleeve is hard to tell from the page.
        .overlay { if model.currentSong != nil || model.preview != nil { shape.strokeBorder(Color.needle, lineWidth: 1.5).allowsHitTesting(false) } }
        .edge(of: (model.preview?.song).flatMap(model.album) ?? model.currentAlbum, $edge).animation(.easeOut(duration: 0.4), value: edge)
        .dynamicTypeSize(...(isFolded ? DynamicTypeSize.large : .xxxLarge))
    }
}
#endif
