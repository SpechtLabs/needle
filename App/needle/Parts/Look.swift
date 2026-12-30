import AppCore
import OpenSubsonic
import SwiftUI

#if os(macOS)
import AppKit
typealias NativeColor = NSColor
typealias NativeImage = NSImage
#else
import UIKit
typealias NativeColor = UIColor
typealias NativeImage = UIImage
#endif

extension Color {
    /// This song is playing now, and nothing else.
    static let needle = Color(light: 0xD94E00, dark: 0xFF8A47)
    static let page = Color(light: 0xFFFFFF, dark: 0x181716)
    static let side = Color(light: 0xF6F5F2, dark: 0x201F1D)
    static let hair = Color.primary.opacity(0.1)
    static let fill = Color.primary.opacity(0.055)
    static let chosen = Color.primary.opacity(0.085)

    /// The system asks for the colour on whatever thread draws, for gradients also beside the main one.
    nonisolated init(light: Int, dark: Int) {
        #if os(macOS)
        self.init(nsColor: NSColor(name: nil) { @Sendable a in a.bestMatch(from: [.aqua, .darkAqua]) == .darkAqua ? .hex(dark) : .hex(light) })
        #else
        self.init(uiColor: UIColor { @Sendable t in t.userInterfaceStyle == .dark ? .hex(dark) : .hex(light) })
        #endif
    }
}

private extension NativeColor {
    nonisolated static func hex(_ v: Int) -> NativeColor { .init(red: CGFloat(v >> 16) / 255, green: CGFloat(v >> 8 & 255) / 255, blue: CGFloat(v & 255) / 255, alpha: 1) }
}

extension View {
    func small() -> some View { font(.subheadline).foregroundStyle(.secondary) }
    /// Names of playlists, albums and the song that plays: the narrow cut of the system's typeface.
    func headline(_ size: Double) -> some View { modifier(Headline(size: size)) }
}

/// Grows with the text size somebody chose. The large ones grow less, they're easy to read as they are.
private struct Headline: ViewModifier {
    var size: Double
    @ScaledMetric(relativeTo: .title2) private var step = 100.0
    func body(content: Content) -> some View { content.font(.system(size: size * (1 + (step / 100 - 1) * min(1, 22 / size)), weight: .bold).width(.condensed)) }
}

/// The small sleeve of a song in a list.
struct Thumb: View {
    var album: Album?
    @ScaledMetric(relativeTo: .body) private var scaled = Fit.cover
    var body: some View { let side = min(scaled, Fit.cover * 1.5); Cover(album: album).frame(width: side, height: side).clipShape(.rect(cornerRadius: 3)) }
}

/// Runs something in the model from a button.
func run(_ body: @escaping @MainActor () async -> Void) { Task { await body() } }

enum Say {
    /// 3:07, or 1:02:40 from a hundred minutes on.
    static func clock(_ seconds: Double) -> String {
        let s = max(0, Int(seconds))
        return s < 6000 ? "\(s / 60):\(two(s % 60))" : "\(s / 3600):\(two(s % 3600 / 60)):\(two(s % 60))"
    }
    private static func two(_ n: Int) -> String { n < 10 ? "0\(n)" : "\(n)" }

    /// "32 minutes", "1 h 38 min".
    static func length(_ seconds: Double) -> String {
        let m = max(1, Int((seconds / 60).rounded()))
        if m < 60 { return m == 1 ? "1 minute" : "\(m) minutes" }
        return m % 60 == 0 ? "\(m / 60) h" : "\(m / 60) h \(m % 60) min"
    }
    static func size(_ n: Int) -> String { n.formatted(.byteCount(style: .file, spellsOutZero: false).locale(Locale(identifier: "en"))) }
    static func count(_ n: Int, _ one: String) -> String { "\(n) \(one)\(n == 1 ? "" : "s")" }

    /// "today", "yesterday", "Sunday", "3 November", "March 2024".
    static func day(_ d: Date, now: Date = .now) -> String {
        let c = Calendar.current
        if c.isDate(d, inSameDayAs: now) { return "today" }
        let days = c.dateComponents([.day], from: c.startOfDay(for: d), to: c.startOfDay(for: now)).day ?? 0
        let en = Locale(identifier: "en_GB")
        if days == 1 { return "yesterday" }
        if days < 7 { return d.formatted(.dateTime.weekday(.wide).locale(en)) }
        if days < 300 { return d.formatted(.dateTime.day().month(.wide).locale(en)) }
        return d.formatted(.dateTime.month(.wide).year().locale(en))
    }

    static var device: String {
        #if os(macOS)
        "Mac"
        #else
        UIDevice.current.userInterfaceIdiom == .pad && !Staging.isDuo ? "iPad" : "iPhone"
        #endif
    }
}
