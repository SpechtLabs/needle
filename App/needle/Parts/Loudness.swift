import AppCore
import AVKit
import MediaPlayer
import SwiftUI

/// Where the sound goes and how loud. On the Mac needle has its own volume; on a phone it's the one of the side buttons.
struct SoundControls: View {
    var ink: Color = .primary
    var width: Double = 84
    /// A line nearby says which device plays and leads to the others.
    var isNamedBelow = false
    @Environment(AppModel.self) private var model

    var body: some View {
        HStack(spacing: 4) {
            #if os(macOS)
            if model.hasVolume {
            Button(model.volume == 0 ? "Unmute" : "Mute", systemImage: model.volume == 0 ? "speaker.slash.fill" : "speaker.wave.2.fill") { model.toggleMute() }
                .labelStyle(.iconOnly).buttonStyle(.plain).font(.system(size: 12)).frame(width: 20, height: 24).help(model.volume == 0 ? "Unmute" : "Mute")
            Slider(value: Binding { model.volume } set: { model.setVolume($0) }, in: 0...1).controlSize(.mini).tint(ink).frame(width: width)
                .accessibilityLabel("Volume").help("Volume, \(Int((model.volume * 100).rounded())) %")
            }
            #endif
            if model.controlled == nil || !isNamedBelow { DeviceButton() }
            // Where the sound of another device goes is set over there.
            if model.controlled == nil { OutputPicker(ink: ink) }
        }
        .foregroundStyle(ink)
    }
}

struct OutputPicker: View {
    var ink: Color = .primary
    var side: Double = 28
    @Environment(AppModel.self) private var model
    var body: some View {
        HStack(spacing: 0) {
            #if os(macOS)
            Menu {
                Picker("Output", selection: Binding { model.chosenOutput } set: { model.chooseOutput($0) }) {
                    Text("Same as the Mac").tag(String?.none)
                    ForEach(model.outputs) { o in Text(o.name).tag(String?.some(o.id)) }
                }
                .pickerStyle(.inline)
            } label: { Image(systemName: "hifispeaker").font(.system(size: 13)).foregroundStyle(ink).frame(width: 24, height: 24).contentShape(.rect) }
                .menuStyle(.button).buttonStyle(.plain).menuIndicator(.hidden).fixedSize().accessibilityLabel("Output").help(model.output.map { "Output: \($0.name)" } ?? "Output")
            #endif
            RoutePicker(ink: ink).frame(width: side, height: side).accessibilityLabel("AirPlay").help("AirPlay")
        }
    }
}

/// The system's own button for AirPlay.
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

/// The device's volume. iOS lets an app show it, not keep one of its own. The simulator draws nothing here.
struct DeviceVolume: UIViewRepresentable {
    var ink: Color
    func makeUIView(context: Context) -> MPVolumeView { MPVolumeView() }
    func updateUIView(_ v: MPVolumeView, context: Context) { v.tintColor = UIColor(ink) }
}
#endif
