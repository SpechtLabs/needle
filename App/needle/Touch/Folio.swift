#if os(iOS)
import AppCore
import OpenSubsonic
import SwiftUI

// A phone that opens like a book. Closed it's a phone like any other. Open, it's a gatefold sleeve: the page somebody was on stays
// on the left, as wide as before, and the right half unfolds from the hinge with what plays. Only sizes decide, so a window of
// that shape on an iPad gets the same.

enum Folio {
    /// Two pages side by side, each about as wide as a phone.
    nonisolated static func isOpen(_ s: CGSize) -> Bool { s.width >= 740 && s.width < 1000 && s.width > s.height && s.height > 500 }
    /// Too narrow for a sidebar next to a page.
    static func isNarrow(_ s: CGSize) -> Bool { s.width > 0 && s.width < 740 }
    /// Nothing that's touched lies closer to the hinge than this.
    static let gutter = 24.0
    /// From the left edge of the safe area to the hinge.
    static func hinge(_ g: GeometryProxy) -> Double { (g.size.width + g.safeAreaInsets.leading + g.safeAreaInsets.trailing) / 2 - g.safeAreaInsets.leading }
    static let motion = Animation.spring(duration: 0.75, bounce: 0.14)
    /// The unprinted inside of the sleeve, seen for the moment before the page lies on it.
    static let lining = Color(light: 0xDCD7CD, dark: 0x0B0A0A)
}

extension View {
    /// The clock lies on the right page, so it takes the ink that can be read there.
    @ViewBuilder func clock(isDark: Bool) -> some View {
        #if compiler(>=6.4)
        if #available(iOS 27, *) { toolbarColorScheme(isDark ? .dark : .light, for: .statusBar) } else { self }
        #else
        self
        #endif
    }
    /// A ground up to the edges of the screen, by numbers. A page that's turning isn't given the room outside the safe area.
    func ground(_ c: Color, _ i: EdgeInsets) -> some View { background { c.padding(.top, -i.top).padding(.bottom, -i.bottom).padding(.trailing, -i.trailing) } }
}

/// The right half swings around the hinge, darker the steeper it stands, as paper does under a lamp.
struct Swing: ViewModifier {
    /// 0 folded away, 1 flat.
    var open: Double
    var insets: EdgeInsets
    func body(content: Content) -> some View {
        content
            .overlay { LinearGradient(colors: [.black.opacity(0.75), .black.opacity(0.35)], startPoint: .leading, endPoint: .trailing).opacity(1 - open).padding(.top, -insets.top).padding(.bottom, -insets.bottom).padding(.trailing, -insets.trailing).allowsHitTesting(false) }
            .rotation3DEffect(.degrees(88 * (1 - open)), axis: (0, 1, 0), anchor: .leading, perspective: 0.55)
            .opacity(open < 0.02 ? 0 : 1)
    }
}
extension AnyTransition {
    @MainActor static func unfold(_ isStill: Bool, _ i: EdgeInsets) -> AnyTransition { isStill ? .opacity : .modifier(active: Swing(open: 0, insets: i), identity: Swing(open: 1, insets: i)) }
}

/// The shadow both pages throw into the fold. Without it two halves are only two columns.
struct Crease: View {
    var isDark: Bool
    var body: some View {
        HStack(spacing: 0) {
            LinearGradient(colors: [.clear, .black.opacity(isDark ? 0.2 : 0.09)], startPoint: .leading, endPoint: .trailing).frame(width: 22)
            LinearGradient(colors: [.black.opacity(isDark ? 0.26 : 0.16), .clear], startPoint: .leading, endPoint: .trailing).frame(width: 30)
        }
        .offset(x: 4).ignoresSafeArea().allowsHitTesting(false).accessibilityHidden(true)
    }
}

/// The page on the left and, while it's open, the player on the right.
struct Gatefold<Page: View>: View {
    var space: Namespace.ID
    var isOpen: Bool
    @ViewBuilder var page: () -> Page
    @Environment(AppModel.self) private var model
    @Environment(Place.self) private var place
    @Environment(\.accessibilityReduceMotion) private var isStill
    @Environment(\.colorScheme) private var scheme
    /// The sleeve on its way from the small player to the right page, from 0 to 1. Nothing while it lies still.
    @State private var flight: Double?

    var body: some View {
        GeometryReader { g in
            // The hinge is in the middle of the screen, not of what the status bar leaves of it.
            let half = Folio.hinge(g), right = g.size.width - half
            HStack(spacing: 0) {
                // The page on the left doesn't move. Everything on it stays under the thumb that was there.
                page().frame(width: isOpen ? half : g.size.width).transaction { $0.animation = nil }.zIndex(1)
                if isOpen {
                    Group {
                        if place.isTyping, place.playlist != nil { ResultsColumn().ground(.page, g.safeAreaInsets) }
                        else { RightPage(space: space, insets: g.safeAreaInsets, hidesSleeve: flight != nil) }
                    }
                    .frame(width: right).transition(.unfold(isStill, g.safeAreaInsets))
                }
            }
            .frame(width: g.size.width, alignment: .leading)
            .background(alignment: .trailing) { if isOpen { Color.clear.frame(width: right).ground(Folio.lining, g.safeAreaInsets).transition(.identity) } }
            .overlay(alignment: .leading) { if isOpen { Crease(isDark: scheme == .dark).offset(x: half - 26).transition(.asymmetric(insertion: .opacity, removal: .identity)) } }
            .overlay(alignment: .topLeading) {
                if let flight, model.currentSong != nil {
                    Flight(at: flight, from: CGRect(x: 26, y: g.size.height - 116, width: 34, height: 34), to: CGRect(x: half + Folio.gutter, y: RightPage.top, width: RightPage.side, height: RightPage.side)) { Cover(album: model.currentAlbum, size: .full) }
                }
            }
        }
        .animation(isStill ? .easeOut(duration: 0.2) : Folio.motion, value: isOpen)
        .onChange(of: isOpen) { _, open in
            guard open, !isStill, !place.showsPlayer else { flight = nil; return }
            flight = 0
            // A frame later, so that the way has a beginning.
            Task { withAnimation(Folio.motion) { flight = 1 } completion: { flight = nil } }
        }
        .environment(\.hasColumn, isOpen)
    }
}

/// Follows a bow instead of a line, and grows on the way.
private struct Flight<Picture: View>: View, Animatable {
    var at: Double
    var from: CGRect, to: CGRect
    @ViewBuilder var picture: () -> Picture
    nonisolated var animatableData: Double { get { at } set { at = newValue } }
    var body: some View {
        let side = from.width + (to.width - from.width) * at, lift = sin(max(0, min(1, at)) * .pi)
        let x = from.midX + (to.midX - from.midX) * at, y = from.midY + (to.midY - from.midY) * at - lift * 46
        picture().frame(width: max(1, side), height: max(1, side)).rotationEffect(.degrees(-7 * lift)).shadow(color: .black.opacity(0.35 * lift), radius: 18 * lift, y: 12 * lift)
            .position(x: x, y: y).allowsHitTesting(false).accessibilityHidden(true)
    }
}

/// What plays, on the right half, in the colour of its sleeve.
private struct RightPage: View {
    static let side = 172.0, top = 20.0
    var space: Namespace.ID
    var insets: EdgeInsets
    var hidesSleeve: Bool
    @Environment(AppModel.self) private var model
    @Environment(Place.self) private var place
    @Environment(\.colorScheme) private var scheme
    @State private var edge: Ground?
    var body: some View {
        let known = edge ?? Grounds.of(model.currentAlbum), g = (known ?? .plain).fitting(isDark: scheme == .dark)
        VStack(alignment: .leading, spacing: 0) {
            if let s = model.currentSong {
                HStack(alignment: .top, spacing: 18) {
                    Button { place.showsPlayer = true } label: { Cover(album: model.currentAlbum, size: .full).frame(width: Self.side, height: Self.side).opacity(hidesSleeve ? 0 : 1) }
                        .buttonStyle(.plain).matchedTransitionSource(id: "sleeve", in: space).accessibilityLabel("Now Playing")
                    VStack(alignment: .leading, spacing: 2) {
                        Text(s.title).headline(28).lineLimit(3).minimumScaleFactor(0.7)
                        Button(s.artist ?? "") { if let id = model.artistID(s) { place.open(.artist(id)) } }.buttonStyle(.plain).foregroundStyle(.secondary).lineLimit(2).multilineTextAlignment(.leading).fixedSize(horizontal: false, vertical: true)
                        Spacer(minLength: 0)
                        Heart(song: s, size: 20).padding(.leading, -11).padding(.bottom, -8)
                    }
                    .frame(maxWidth: .infinity, alignment: .leading).frame(height: Self.side)
                }
                .contextMenu { SongMenu(songs: [s]) }
                SeekBar(height: 5, isStacked: true).padding(.top, 18)
                Transport(size: 30, gap: 46).frame(maxWidth: .infinity).padding(.top, 2)
                TouchQueue(part: .column).environment(\.rowGround, .clear).padding(.horizontal, -18).padding(.top, 10)
            } else {
                Spacer()
                Text("Nothing is playing").headline(30)
                Text("Pick a playlist on the left, or look up a song.").foregroundStyle(.secondary).padding(.top, 4)
                Spacer()
            }
        }
        .padding(.leading, Folio.gutter).padding(.trailing, Folio.gutter).padding(.top, Self.top).frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .leading)
        .foregroundStyle(g.ink, g.ink.opacity(0.75), g.ink.opacity(0.3)).tint(g.ink)
        .ground(known == nil ? Color.side : g.color, insets).environment(\.colorScheme, g.isDark ? .dark : .light).clock(isDark: known == nil ? scheme == .dark : g.isDark)
        .edge(of: model.currentAlbum, $edge).animation(.easeOut(duration: 0.4), value: edge)
    }
}
#endif
