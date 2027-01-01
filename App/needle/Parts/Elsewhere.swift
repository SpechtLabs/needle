import AppCore
import OpenSubsonic
import SwiftUI

extension Device {
    var symbol: String { switch kind { case .tv: "appletv"; case .phone: "iphone"; case .pad: "ipad"; case .mac: "laptopcomputer"; case .web: "macwindow" } }
}

/// The devices to play on. The same list in a menu of the player and in the menu bar.
struct DeviceItems: View {
    @Environment(AppModel.self) private var model
    var body: some View { Self.items(model) }

    @ViewBuilder static func items(_ model: AppModel) -> some View {
        let it = model.controlled
        Section("Play On") {
            Toggle(isOn: Binding { it == nil } set: { _ in model.controlHere() }) { Label("This \(Say.device)", systemImage: here) }
            ForEach(model.devices) { d in
                Toggle(isOn: Binding { it?.id == d.id } set: { _ in run { await model.control(d) } }) {
                    Label { Text(d.name); if let n = d.now { Text("\(n.playing ? "Plays" : "Paused:") \(n.title)") } } icon: { Image(systemName: d.symbol) }
                }
            }
        }
        if it != nil, model.currentSong != nil { Button("Bring the Music Here", systemImage: "arrow.down.left") { run { await model.bringHere() } } }
    }
    private static var here: String {
        #if os(macOS)
        "laptopcomputer"
        #else
        UIDevice.current.userInterfaceIdiom == .pad ? "ipad" : "iphone"
        #endif
    }
}

/// Picks the device the music plays on. Without another one there's nothing to pick, and no button.
struct DeviceButton: View {
    var side = 28.0
    var size = 13.0
    /// Says where it plays, in words.
    var isNamed = false
    @Environment(AppModel.self) private var model
    var body: some View {
        let d = model.controlled
        if d != nil || !model.devices.isEmpty {
            Menu { DeviceItems() } label: {
                if isNamed, let d {
                    Label("Plays \(d.place)", systemImage: d.symbol).lineLimit(1).contentShape(.rect)
                } else {
                    Image(systemName: d?.symbol ?? "rectangle.on.rectangle").font(.system(size: size, weight: d == nil ? .regular : .semibold)).frame(width: side, height: side)
                        .background { if d != nil { Circle().fill(.primary.opacity(0.2)).padding(side > 30 ? 3 : 0) } }.contentShape(.rect)
                }
            }
            .menuStyle(.button).buttonStyle(.plain).menuIndicator(.hidden).fixedSize(horizontal: !isNamed, vertical: true)
            .accessibilityLabel(d.map { "Plays \($0.place)" } ?? "Play on another device").help("Play on another device")
        }
    }
}

/// Another device plays and this one doesn't, or this one controls a device where nothing is on.
struct ElsewhereNote: View {
    @Environment(AppModel.self) private var model
    var body: some View {
        if let d = model.controlled, model.currentSong == nil {
            note(d.symbol, d.name, model.isFarKnown ? "Nothing is on. What you play goes there" : "Asking what it plays") { Menu("Change") { DeviceItems() }.menuStyle(.button).menuIndicator(.hidden).fixedSize() }
        } else if let d = model.elsewhere, let n = d.now {
            note(d.symbol, n.title, "Plays \(d.place)") { Button("Control") { run { await model.control(d) } }.accessibilityLabel("Control \(d.name)") }
        } else if model.controlled == nil, model.currentSong == nil, !model.devices.isEmpty {
            // With nothing on, there's no player that could have the button.
            note("rectangle.on.rectangle", "Play on another device", model.devices.map(\.name).formatted(.list(type: .and))) { Menu("Choose") { DeviceItems() }.menuStyle(.button).menuIndicator(.hidden).fixedSize() }
        }
    }
    private func note(_ symbol: String, _ title: String, _ text: String, @ViewBuilder _ button: () -> some View) -> some View {
        HStack(spacing: 10) {
            Image(systemName: symbol).font(.system(size: 17)).foregroundStyle(.secondary).frame(width: 24)
            VStack(alignment: .leading, spacing: 1) { Text(title).fontWeight(.medium).lineLimit(1); Text(text).font(.callout).foregroundStyle(.secondary).lineLimit(2) }
            Spacer(minLength: 4)
            #if os(macOS)
            button().buttonStyle(QuietButton())
            #else
            button().buttonStyle(CapsuleButton())
            #endif
        }
        .padding(.vertical, 8).padding(.leading, 10).padding(.trailing, 8)
        .background { RoundedRectangle(cornerRadius: 12).fill(Color.page).strokeBorder(Color.hair) }
    }
}
