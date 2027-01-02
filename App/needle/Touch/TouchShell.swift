#if os(iOS)
import AppCore
import OpenSubsonic
import SwiftUI

/// iPhone and iPad. What decides is the width of the window, so a narrow iPad window is a phone.
struct Shell: View {
    @Environment(Place.self) private var place
    @Environment(\.horizontalSizeClass) private var width
    @Environment(\.colorScheme) private var scheme
    @Namespace private var space
    @State private var size = CGSize.zero
    @Environment(AppModel.self) private var model

    /// The names of the pages in the bars are in the same narrow cut as everywhere else.
    init() {
        // The mark on a tab is ink. It's a hint, and nothing is wrong.
        let tabs = UITabBarAppearance(); tabs.configureWithDefaultBackground()
        for l in [tabs.stackedLayoutAppearance, tabs.inlineLayoutAppearance, tabs.compactInlineLayoutAppearance] { for s in [l.normal, l.selected] { s.badgeBackgroundColor = .label } }
        UITabBar.appearance().standardAppearance = tabs
        let bar = UINavigationBar.appearance()
        bar.largeTitleTextAttributes = [.font: UIFontMetrics(forTextStyle: .largeTitle).scaledFont(for: .systemFont(ofSize: 40, weight: .bold, width: .condensed), maximumPointSize: 56)]
        bar.titleTextAttributes = [.font: UIFontMetrics(forTextStyle: .headline).scaledFont(for: .systemFont(ofSize: 18, weight: .bold, width: .condensed), maximumPointSize: 24)]
    }

    var body: some View {
        @Bindable var place = place
        let isPhone = width == .compact || Folio.isOpen(size) || Folio.isNarrow(size)
        Group { if isPhone { PhoneShell(space: space, isOpen: width != .compact && Folio.isOpen(size)) } else { PadShell(space: space) } }
            .environment(\.isWide, false).tint(.primary)
            // The whole window, also while the keyboard covers a part of it.
            .background { Color.clear.ignoresSafeArea().onGeometryChange(for: CGSize.self) { $0.size } action: { size = $0 } }
            .onChange(of: isPhone, initial: true) { place.isPhone = isPhone }
            // Whatever starts it, here or on the lock screen, brings the bar back.
            .onChange(of: model.isPlaying) { _, plays in if plays { withAnimation(.snappy) { place.isAway = false } } }
            .fullScreenCover(isPresented: $place.showsPlayer) { PlayerStack(isDark: scheme == .dark).navigationTransition(.zoom(sourceID: "sleeve", in: space)) }
            .sheet(isPresented: Binding { place.showsQueue && !place.showsPlayer } set: { place.showsQueue = $0 }) { QueueSheet() }
            .sharingSheet(isOn: !place.showsPlayer)
            .sheet(isPresented: $place.showsSettings) { NavigationStack { SettingsPage() }.presentationSizing(.form) }
    }
}

// MARK: Phone

private struct PhoneShell: View {
    var space: Namespace.ID
    /// Opened like a book, what plays has a page of its own.
    var isOpen: Bool
    @Environment(AppModel.self) private var model
    @Environment(Place.self) private var place
    @State private var row = TabRow()
    /// iOS 27 doesn't tell VoiceOver about folded tabs.
    @Environment(\.accessibilityVoiceOverEnabled) private var isSpoken
    var body: some View {
        Gatefold(space: space, isOpen: isOpen) { tabs }
    }
    private var tabs: some View {
        @Bindable var place = place
        return TabView(selection: $place.tab) {
            Tab("Home", systemImage: "house", value: Place.Tab.home) { stack(.home) { HomePage() } }
            Tab("Playlists", systemImage: "music.note.list", value: Place.Tab.playlists) { stack(.playlists) { PlaylistsPage() } }.badge(model.composer.unsaved.isEmpty ? nil : Text("\(model.composer.unsaved.count)").accessibilityLabel("\(model.composer.unsaved.count) not saved"))
            Tab("Library", systemImage: "square.stack", value: Place.Tab.library) { stack(.library) { LibraryFront() } }
            Tab("Search", systemImage: "magnifyingglass", value: Place.Tab.search, role: .search) { stack(.search) { PhoneSearch() } }
        }
        .environment(\.horizontalSizeClass, .compact).tabBarMinimizeBehavior(showsBar && !isSpoken ? .onScrollDown : .never).environment(\.rowInset, 8).environment(\.isCovered, place.showsPlayer)
        .background { TabWatch(row: row).ignoresSafeArea() }
        .overlay { PlayerBar(space: space, row: row, isShown: showsBar).environment(\.isCovered, place.showsPlayer) }
        .onReceive(NotificationCenter.default.publisher(for: UIResponder.keyboardWillShowNotification)) { _ in row.hasKeyboard = true }
        .onReceive(NotificationCenter.default.publisher(for: UIResponder.keyboardWillHideNotification)) { _ in row.hasKeyboard = false }
        .sheet(isPresented: Binding { place.isNaming } set: { if !$0, place.isNaming { place.name("") } }) { NewPlaylistPage().padding(.top, 32).presentationDetents([.height(300), .medium]).presentationBackground(Color.page).presentationDragIndicator(.visible) }
    }
    /// The keyboard would carry it up into the page.
    private var showsBar: Bool { !isOpen && !row.hasKeyboard && place.hasBar }
    private func stack(_ t: Place.Tab, @ViewBuilder _ root: @escaping () -> some View) -> some View {
        NavigationStack(path: Binding { place.paths[t] ?? [] } set: { place.paths[t] = $0 }) {
            // Every page for itself: what a stack sets aside doesn't get through to a list on some of them.
            Measured { root() }.modifier(RoomForBar(row: row, isShown: showsBar)).navigationDestination(for: Page.self) { p in Measured { PageView(page: p) }.modifier(RoomForBar(row: row, isShown: showsBar)) }
        }
        .animation(.easeOut(duration: 0.2), value: place.message)
    }
}

/// The player with the pages opened from it. An iPad shows those in its window, and its way back knows the player.
private struct PlayerStack: View {
    var isDark: Bool
    @Environment(Place.self) private var place
    @Namespace private var space
    var body: some View {
        @Bindable var place = place
        if place.isPhone {
            NavigationStack(path: $place.playerPath) {
                player.toolbarVisibility(.hidden, for: .navigationBar)
                    .navigationDestination(for: Page.self) { p in
                        Measured { PageView(page: p) }.environment(\.rowInset, 8).environment(\.horizontalSizeClass, .compact)
                            // What plays stays at hand, and a tap leads straight back to it.
                            .safeAreaInset(edge: .bottom, spacing: 0) {
                                VStack(spacing: 0) { Toast(); if !place.isTyping { MiniPlayer(space: space).padding(.horizontal, 21).padding(.bottom, 6) } }.animation(.easeOut(duration: 0.2), value: place.message)
                            }
                    }
            }
        } else { player }
    }
    /// It covers the pages and what they say, so it says it itself.
    private var player: some View { PlayerPage(isDark: isDark).overlay(alignment: .bottom) { Toast() }.animation(.easeOut(duration: 0.2), value: place.message) }
}

extension EnvironmentValues {
    /// The player lies over these pages. If one of them is open there as well, the keyboard belongs to that one.
    @Entry var isCovered = false
}

/// The page behind a name. The same ones on both devices.
struct PageView: View {
    var page: Page
    @Environment(AppModel.self) private var model
    @Environment(Place.self) private var place
    var body: some View {
        Group {
            switch page {
            case .playlist(let id): if let p = model.list(id) { TouchPlaylist(playlist: p).id(id) } else { ContentUnavailableView("This playlist is gone", systemImage: "music.note.list") }
            case .album(let id): if let a = model.catalogue.album(id) { TouchAlbum(album: a).id(id) }
            case .artist(let id): if let a = model.catalogue.artists.first(where: { $0.id == id }) { TouchArtist(artist: a).id(id) }
            case .songs, .albums, .artists: LibraryPage(shelf: page)
            case .downloaded: DownloadedPage()
            case .upNext: TouchQueue(part: .page)
            case .home: HomePage()
            case .playlists: PlaylistsPage()
            case .favorites: TouchFavorites()
            case .describe: DescribePage()
            case .draft(let id): DescribePage(id: id)
            case .search, .nowPlaying: TouchSearch()
            }
        }
        .background(Color.page)
    }
}

// MARK: iPad

nonisolated private struct OpenAbove: Shape { func path(in r: CGRect) -> Path { Path(CGRect(x: r.minX, y: r.minY - 200, width: r.width, height: r.height + 200)) } }

private struct PadShell: View {
    var space: Namespace.ID
    @Environment(AppModel.self) private var model
    @Environment(Place.self) private var place
    @Environment(\.dynamicTypeSize) private var type

    var body: some View {
        GeometryReader { window in
        NavigationSplitView(columnVisibility: Binding { place.showsSidebar ? .all : .detailOnly } set: { place.showsSidebar = $0 != .detailOnly }) {
            Sidebar().toolbar { ToolbarItem(placement: .topBarTrailing) { SettingsButton() } }.navigationSplitViewColumnWidth(type.isAccessibilitySize ? 350 : 260)
        } detail: {
            GeometryReader { g in
                // Upright, even the largest iPad has one column. The keyboard takes height, so only the width counts.
                // Very large text needs the room of a third column itself.
                let hasColumn = window.size.width > 1080 && g.size.width > 680 && !type.isAccessibilitySize
                HStack(spacing: 0) {
                    VStack(spacing: 0) {
                        Measured { page }.frame(maxWidth: .infinity, maxHeight: .infinity)
                            // Shelves end at the column; the colour of a sleeve goes on under the status bar.
                            .clipShape(OpenAbove())
                            .overlay(alignment: .bottom) { Toast() }.animation(.easeOut(duration: 0.2), value: place.message)
                        if !hasColumn, !place.isTyping { ElsewhereNote().padding(.horizontal, 14).padding(.bottom, 8); Dock(space: space, isLarge: g.size.width > 700 && !type.isAccessibilitySize && !place.isNaming && place.page != .search && place.page != .upNext) }
                    }
                    .environment(\.rowInset, Fit.side - 8)
                    if hasColumn {
                        Divider().ignoresSafeArea()
                        Group { if place.isTyping, isList { ResultsColumn() } else { PlayingColumn() } }.padding(.top, place.isTyping && isList ? 0 : -6).frame(width: min(400, max(330, g.size.width * 0.33)))
                    }
                }
                .environment(\.hasColumn, hasColumn)
            }
            .background(Color.page)
            // The system's bar spans both columns and takes the taps meant for the right one.
            .toolbarVisibility(.hidden, for: .navigationBar)
        }
        .navigationSplitViewStyle(.balanced)
        }
    }
    private var isList: Bool { place.page == .upNext || place.playlist != nil }
    @ViewBuilder private var page: some View { if place.isNaming { NewPlaylistPage() } else { PageView(page: place.page) } }
}

extension EnvironmentValues {
    /// The playing song and the queue stand beside the page, and give their room to the results.
    @Entry var hasColumn = false
}

/// On a wide iPad the results take the right column, so the playlist stays where it is.
struct ResultsColumn: View {
    @Environment(AppModel.self) private var model
    @Environment(Place.self) private var place
    var body: some View {
        VStack(spacing: 0) {
            HStack(spacing: 10) {
                HStack(spacing: 8) { Image(systemName: "magnifyingglass").foregroundStyle(.secondary); LineField(prompt: "Find a song", startsFocused: true) }
                    .padding(.horizontal, 14).frame(minHeight: 44).background(Color.fill, in: .capsule)
                Button("Done") { place.endTyping() }.buttonStyle(CapsuleButton())
            }
            // What was just done stands here, so that it doesn't cover the row it talks about.
            Group {
                if place.message != nil { HStack { Said(); Spacer(minLength: 0) } } else {
                    HStack {
                        Text(place.isSuggesting ? "Might fit" : place.isSplit ? Say.count(place.found.count, "song") : " "); Spacer()
                        Text(place.playlist.map { "into \($0.name)" } ?? "into the queue").lineLimit(1)
                    }
                    .small()
                }
            }
            .frame(minHeight: 24).padding(.top, 10).padding(.bottom, 4)
            TouchResults()
        }
        .padding(.horizontal, 16).padding(.top, 8)
    }
}

// MARK: What both use

/// The buttons above a page: the system's bar on a phone, and on the iPad a bar that belongs to the page alone.
private struct PageBar<Buttons: View>: ViewModifier {
    var title: (String, String)?
    /// Over a colour the buttons take the ink that can be read there.
    var scheme: ColorScheme?
    /// Nothing but the colour of a sleeve is behind the buttons.
    var isColoured = false
    @Environment(\.colorScheme) private var outside
    @ViewBuilder var buttons: () -> Buttons
    @Environment(Place.self) private var place
    func body(content: Content) -> some View {
        if place.isPhone {
            content.toolbar {
                if let title { ToolbarItem(placement: .principal) { words(title) } }
                ToolbarItemGroup(placement: .topBarTrailing) { buttons() }
            }
            .scrollEdgeEffectStyle(isColoured ? .automatic : .hard, for: .top)
        } else {
            content.safeAreaBar(edge: .top) {
                HStack(spacing: 10) {
                    if !place.showsSidebar { Button("Show Sidebar", systemImage: "sidebar.left") { place.showsSidebar = true }.labelStyle(.iconOnly).buttonStyle(RoundButton()) }
                    if !place.back.isEmpty { Button("Back", systemImage: "chevron.left") { place.goBack() }.labelStyle(.iconOnly).buttonStyle(RoundButton()) }
                    if let title { HStack(alignment: .firstTextBaseline, spacing: 10) { Text(title.0).headline(22); Text(title.1).small() }.lineLimit(1).padding(.leading, 4) }
                    Spacer(minLength: 8)
                    buttons().buttonStyle(RoundButton()).labelStyle(.iconOnly)
                }
                .padding(.horizontal, Fit.side - 6).padding(.top, 6).padding(.bottom, 4).environment(\.colorScheme, scheme ?? outside)
            }
            // Under a name the list has to end; under nothing it may fade.
            .scrollEdgeEffectStyle(title == nil ? .automatic : .hard, for: .top)
        }
    }
    private func words(_ t: (String, String)) -> some View { VStack(spacing: 0) { Text(t.0).headline(18).lineLimit(1); if !t.1.isEmpty { Text(t.1).font(.caption).foregroundStyle(.secondary) } } }
}
extension View {
    func pageBar(_ title: (String, String)?, scheme: ColorScheme? = nil, isColoured: Bool = false, @ViewBuilder _ buttons: @escaping () -> some View) -> some View { modifier(PageBar(title: title, scheme: scheme, isColoured: isColoured, buttons: buttons)) }
}

struct RoundButton: ButtonStyle {
    @Environment(\.isEnabled) private var isEnabled
    func makeBody(configuration c: Configuration) -> some View { c.label.font(.body.weight(.medium)).lineLimit(1).padding(.horizontal, 12).frame(minWidth: 44, minHeight: 44).glassEffect(.regular.interactive(), in: .capsule).opacity(isEnabled ? 1 : 0.4).contentShape(.capsule) }
}

struct CapsuleButton: ButtonStyle {
    @Environment(\.isEnabled) private var isEnabled
    func makeBody(configuration c: Configuration) -> some View { c.label.font(.subheadline.weight(.semibold)).lineLimit(1).padding(.horizontal, 14).frame(minHeight: 36).background(c.isPressed ? Color.chosen : .fill, in: .capsule).opacity(isEnabled ? 1 : 0.4).contentShape(.capsule) }
}

/// The two commands a song has everywhere, behind a swipe.
struct SwipeCommands: View {
    var songs: [Song]
    @Environment(Place.self) private var place
    var body: some View {
        // The first one is also what a long swipe does, so it has the colour.
        Button("Play Next", systemImage: "text.line.first.and.arrowtriangle.forward") { place.perform(.next, songs) }.labelStyle(.iconOnly).tint(.needle)
        Button("Add to Queue", systemImage: "text.line.last.and.arrowtriangle.forward") { place.perform(.queue, songs) }.labelStyle(.iconOnly).tint(Color(light: 0x6E6B66, dark: 0x55534F))
    }
}
#endif
