import SwiftUI
import WidgetKit
#if os(macOS)
import AppKit
#else
import UIKit
#endif

@main struct NeedleWidgets: WidgetBundle {
    var body: some Widget { NowPlayingWidget(); PlaylistsWidget() }
}

struct Moment: TimelineEntry { var date: Date; var board: Board? }

/// The app says when something changed, so there's nothing to plan ahead.
struct Reader: TimelineProvider {
    func placeholder(in _: Context) -> Moment { Moment(date: .now, board: nil) }
    func getSnapshot(in _: Context, completion: @escaping (Moment) -> Void) { completion(Moment(date: .now, board: Board.load())) }
    func getTimeline(in _: Context, completion: @escaping (Timeline<Moment>) -> Void) { completion(Timeline(entries: [Moment(date: .now, board: Board.load())], policy: .never)) }
}

private struct Sleeve: View {
    var cover: String?
    var body: some View {
        if let u = Board.picture(cover), let i = Self.image(u) { i.resizable().widgetAccentedRenderingMode(.fullColor).scaledToFit().clipShape(.rect(cornerRadius: 4)) }
        else { RoundedRectangle(cornerRadius: 4).fill(.quaternary).overlay { Image(systemName: "music.note").foregroundStyle(.secondary) }.aspectRatio(1, contentMode: .fit) }
    }
    private static func image(_ u: URL) -> Image? {
        #if os(macOS)
        NSImage(contentsOf: u).map(Image.init(nsImage:))
        #else
        UIImage(contentsOfFile: u.path).map(Image.init(uiImage:))
        #endif
    }
}

// MARK: Now Playing

struct NowPlayingWidget: Widget {
    private var families: [WidgetFamily] {
        #if os(macOS)
        [.systemSmall, .systemMedium]
        #else
        [.systemSmall, .systemMedium, .accessoryRectangular, .accessoryCircular, .accessoryInline]
        #endif
    }
    var body: some WidgetConfiguration {
        StaticConfiguration(kind: "now", provider: Reader()) { NowPlayingView(now: $0.board?.now) }
            .configurationDisplayName("Now Playing").description("The song that plays, with its sleeve.").supportedFamilies(families)
    }
}

private struct NowPlayingView: View {
    var now: Board.Now?
    @Environment(\.widgetFamily) private var family
    @Environment(\.colorScheme) private var scheme
    @Environment(\.widgetRenderingMode) private var mode

    var body: some View {
        let g = now?.ground?.fitting(isDark: scheme == .dark)
        content.foregroundStyle(mode == .fullColor ? g?.ink ?? .primary : .primary)
            .containerBackground(for: .widget) { if let g { g.color } else { Rectangle().fill(.background) } }
            .widgetURL(URL(string: "needle://player"))
    }

    @ViewBuilder private var content: some View {
        switch family {
        #if os(iOS)
        case .accessoryInline: Label(now?.title ?? "needle", systemImage: "music.note")
        case .accessoryCircular: button(18).frame(maxWidth: .infinity, maxHeight: .infinity).background { AccessoryWidgetBackground() }.clipShape(.circle)
        case .accessoryRectangular:
            HStack(spacing: 8) {
                VStack(alignment: .leading, spacing: 1) { Text(now?.title ?? "Nothing is playing").fontWeight(.semibold).lineLimit(2); if let a = now?.artist { Text(a).foregroundStyle(.secondary).lineLimit(1) } }
                Spacer(minLength: 0)
                if now != nil { button(18) }
            }
        #endif
        case .systemMedium:
            HStack(spacing: 16) {
                Sleeve(cover: now?.cover)
                VStack(alignment: .leading, spacing: 0) {
                    names(20, lines: 2)
                    if let f = now?.from { Text("from \(f)").font(.caption).opacity(0.8).lineLimit(1).padding(.top, 3) }
                    Spacer(minLength: 6)
                    if now != nil {
                        HStack(spacing: 22) {
                            button(22)
                            Button(intent: NextSong()) { Image(systemName: "forward.fill").font(.system(size: 18)).frame(minWidth: 32, minHeight: 32).contentShape(.rect) }.buttonStyle(.plain).accessibilityLabel("Next Song")
                        }
                    }
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .leading)
            }
        default:
            VStack(alignment: .leading, spacing: 0) {
                HStack(alignment: .top) { Sleeve(cover: now?.cover).frame(maxHeight: 76); Spacer(minLength: 4); if now != nil { button(20) } }
                Spacer(minLength: 6)
                names(16, lines: 2)
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .leading)
        }
    }

    private func names(_ size: Double, lines: Int) -> some View {
        VStack(alignment: .leading, spacing: 1) {
            Text(now?.title ?? "Nothing is playing").font(.system(size: size, weight: .bold).width(.condensed)).lineLimit(lines).minimumScaleFactor(0.8)
            if let a = now?.artist, !a.isEmpty { Text(a).font(.footnote).lineLimit(1) }
        }
    }
    private func button(_ size: Double) -> some View {
        let isPlaying = now?.isPlaying == true
        return Button(intent: TogglePlaying()) { Image(systemName: isPlaying ? "pause.fill" : "play.fill").font(.system(size: size)).frame(minWidth: 32, minHeight: 32).contentShape(.rect) }
            .buttonStyle(.plain).accessibilityLabel(isPlaying ? "Pause" : "Play")
    }
}

// MARK: Playlists

struct PlaylistsWidget: Widget {
    var body: some WidgetConfiguration {
        StaticConfiguration(kind: "lists", provider: Reader()) { PlaylistsView(lists: $0.board?.lists ?? []) }
            .configurationDisplayName("Playlists").description("The playlists you put on last. The button plays one, a tap on its name opens it.").supportedFamilies([.systemMedium, .systemLarge])
    }
}

private struct PlaylistsView: View {
    var lists: [Board.List]
    @Environment(\.widgetFamily) private var family
    var body: some View {
        let n = family == .systemLarge ? 6 : 3
        VStack(alignment: .leading, spacing: 0) {
            if lists.isEmpty { Text("No playlists yet").font(.headline); Text("Make one in needle and it shows up here.").font(.footnote).foregroundStyle(.secondary) }
            ForEach(lists.prefix(n)) { l in
                HStack(spacing: 10) {
                    Link(destination: URL(string: "needle://playlist?id=\(l.id.addingPercentEncoding(withAllowedCharacters: .alphanumerics) ?? "")")!) {
                        HStack(spacing: 10) {
                            Sleeve(cover: l.cover).frame(width: 36, height: 36)
                            VStack(alignment: .leading, spacing: 0) { Text(l.name).font(.subheadline.weight(.semibold)).lineLimit(1); Text(l.songs == 1 ? "1 song" : "\(l.songs) songs").font(.caption).foregroundStyle(.secondary) }
                            Spacer(minLength: 0)
                        }
                        .contentShape(.rect)
                    }
                    // The list that's on pauses and goes on; another one starts.
                    Group { if l.isPlaying { Button(intent: TogglePlaying()) { icon("pause.fill") } } else { Button(intent: PlayList(l.id)) { icon("play.fill") } } }
                        .buttonStyle(.plain).accessibilityLabel(l.isPlaying ? "Pause" : "Play \(l.name)")
                }
                .frame(maxHeight: .infinity)
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading).containerBackground(.background, for: .widget)
    }
    private func icon(_ s: String) -> some View { Image(systemName: s).font(.system(size: 16)).frame(width: 36, height: 36).contentShape(.rect) }
}
