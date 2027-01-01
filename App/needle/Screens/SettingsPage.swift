import AppCore
import Playback
import Suggestions
import SwiftUI

struct SettingsPage: View {
    @Environment(AppModel.self) private var model
    @Environment(\.dismiss) private var dismiss
    @State private var isConnecting = false
    @State private var isClearing = false

    var body: some View {
        Form {
            Section("Server") {
                LabeledContent("Address", value: model.settings.server?.address.host() ?? "None")
                LabeledContent("State", value: state)
                Button("Use Another Server…") { isConnecting = true }
                Toggle("Stay offline", isOn: Binding { model.prefersOffline } set: { on in run { await model.setOffline(on) } }).tint(.green)
            }
            Section {
                Picker("At home", selection: bind(\.quality.open)) { choices }
                Picker("On mobile data", selection: bind(\.quality.metered)) { choices }
            } header: { Text("Sound") } footer: { Text("“Best that fits” plays the file as it is while the connection can carry it, and a smaller copy otherwise. A small MP3 stays as it is.") }
            Section {
                Picker("Room for music saved while playing", selection: bind(\.cacheLimit)) { ForEach([5, 10, 20, 50, 100, 200], id: \.self) { Text("\($0) GB").tag($0 << 30) } }
                LabeledContent("Downloaded", value: model.space.kept > 0 ? Say.size(model.space.kept) : "Nothing")
                LabeledContent("Saved while playing", value: model.space.cached > 0 ? Say.size(model.space.cached) : "Nothing")
                Toggle("Download the file as it is", isOn: bind(\.keepsOriginals)).tint(.green)
                Toggle("Fetch playlists and albums you played lately", isOn: bind(\.loadsRecent)).tint(.green)
                Button("Remove What Was Saved While Playing…") { isClearing = true }
            } header: { Text("On this \(Say.device)") } footer: { Text("Downloads don't count towards the room, stay until you remove them, and wait for Wi-Fi. Songs with \(Image(systemName: "arrow.down.circle.fill")) play without a connection.") }
            OtherDevices()
            SuggestionSettings()
            NeverSuggested()
            #if os(macOS)
            Section("Playing") {
                Toggle("Set the output to the song's sample rate", isOn: bind(\.matchesOutputRate)).tint(.green)
            }
            #endif
        }
        .formStyle(.grouped).navigationTitle("Settings").tint(.primary)
        .confirmationDialog("Remove \(Say.size(model.space.cached)) of music from this \(Say.device)?", isPresented: $isClearing) { Button("Remove", role: .destructive) { run { await model.clearCache() } } } message: { Text("Your downloads stay. The rest is fetched again when you play it.") }
        .sheet(isPresented: $isConnecting) { Connect(done: { isConnecting = false }).frame(minWidth: 380, minHeight: 480).overlay(alignment: .topTrailing) { Button("Cancel") { isConnecting = false }.padding() } }
        #if os(iOS)
        .toolbar { Button("Done") { dismiss() } }
        #endif
    }

    @ViewBuilder private var choices: some View {
        Text("Best that fits").tag(Quality.Choice.automatic); Text("The file as it is").tag(Quality.Choice.original)
        Text("Opus, 192 kbit/s").tag(Quality.Choice.opus192); Text("Opus, 128 kbit/s").tag(Quality.Choice.opus128); Text("Opus, 96 kbit/s").tag(Quality.Choice.opus96)
    }
    private func bind<T>(_ p: WritableKeyPath<AppCore.Settings, T> & Sendable) -> Binding<T> { Binding { model.settings[keyPath: p] } set: { v in model.change { $0[keyPath: p] = v } } }
    private var state: String {
        switch model.connection { case .noServer: "None"; case .connecting: "Connecting"; case .connected: model.prefersOffline ? "Offline by choice" : "Connected"; case .unreachable: "Can't be reached"; case .refused: "Doesn't let needle in" }
    }
}

/// The devices of this account, and where they find each other if that's not where the music is.
private struct OtherDevices: View {
    @Environment(AppModel.self) private var model
    @State private var address = ""
    var body: some View {
        Section {
            LabeledContent("Open now", value: !model.isLinked ? "Not available" : model.devices.isEmpty ? "None" : model.devices.map(\.name).formatted(.list(type: .and)))
            TextField("Web player's address", text: $address, prompt: Text("Same as the server")).onSubmit(save).onDisappear(perform: save).autocorrectionDisabled()
                #if os(iOS)
                .keyboardType(.URL).textInputAutocapitalization(.never)
                #endif
        } header: { Text("Other devices") } footer: { Text("needle on your other devices can play what you pick here, and the other way round. They find each other through the server of needle's web player.") }
        .onAppear { address = model.settings.relay?.absoluteString ?? "" }
    }
    private func save() {
        let u = Server.address(from: address)
        guard u != nil || address.isEmpty, u != model.settings.relay else { return }
        model.change { $0.relay = u }; model.findDevices()
    }
}

/// What somebody ruled out, with the way back.
private struct NeverSuggested: View {
    @Environment(AppModel.self) private var model
    var body: some View {
        let never = model.neverSuggested
        if !never.songs.isEmpty || !never.artists.isEmpty {
            Section {
                ForEach(never.artists, id: \.id) { a in row(a.name, "Artist") { model.steer(artist: a.id, .neutral) } }
                ForEach(never.songs) { s in row(s.title, s.artist ?? "") { model.steer([s], .neutral) } }
            } header: { Text("Never suggested") } footer: { Text("Your server keeps these as one star, so they count on all your devices.") }
        }
    }
    private func row(_ name: String, _ note: String, _ act: @escaping () -> Void) -> some View {
        HStack {
            VStack(alignment: .leading, spacing: 1) { Text(name).lineLimit(1); Text(note).font(.footnote).foregroundStyle(.secondary).lineLimit(1) }
            Spacer()
            Button("Suggest Again", action: act).buttonStyle(.borderless).accessibilityLabel("Suggest \(name) again")
        }
    }
}

/// Who's asked for songs that fit a playlist. The text says what leaves the device before anything does.
private struct SuggestionSettings: View {
    @Environment(AppModel.self) private var model
    @State private var address = ""
    @State private var name = ""
    @State private var key = ""
    @State private var hasKey = false

    var body: some View {
        let s = model.settings.suggestions
        Section {
            Picker("Ask", selection: Binding { s.kind } set: { k in model.change { $0.suggestions.kind = k } }) {
                Text("Nobody").tag(SuggestionSource.Kind.off); Text("Apple's model on this \(Say.device)").tag(SuggestionSource.Kind.apple); Text("Claude, or a server of your own").tag(SuggestionSource.Kind.address)
            }
            if s.kind == .address {
                TextField("Address", text: $address).onSubmit(save).autocorrectionDisabled()
                TextField("Model", text: $name).onSubmit(save).autocorrectionDisabled()
                SecureField("Key", text: $key, prompt: Text(hasKey ? "Saved in the keychain" : "None")).onSubmit(save)
                Button("Save", action: save).disabled(Server.address(from: address) == nil || name.isEmpty || (key.isEmpty && address == s.address.absoluteString && name == s.model))
            }
        } header: { Text("Suggestions for playlists") } footer: { Text(note(s.kind)) }
        .onAppear { address = s.address.absoluteString; name = s.model; hasKey = model.hasSuggestionKey }
    }

    private func note(_ k: SuggestionSource.Kind) -> String {
        switch k {
        case .off: "needle can look through your library for songs that fit a playlist. A language model does the choosing."
        case .apple: AppleModel.problem ?? "Nothing leaves this \(Say.device). It sees only some fifty songs near your playlist at a time, so its ideas are plainer."
        case .address: "Each time you ask, the playlist and the titles, artists, albums, years and genres of your whole library go to this address. No sound, no files, nothing about you. Works with any server that speaks Anthropic's Messages API."
        }
    }
    private func save() {
        guard let url = Server.address(from: address), !name.isEmpty else { return }
        model.change { $0.suggestions.address = url; $0.suggestions.model = name }
        // A key belongs to the address it was typed for.
        if !key.isEmpty { model.setSuggestionKey(key); key = "" }
        address = url.absoluteString; hasKey = model.hasSuggestionKey
    }
}
