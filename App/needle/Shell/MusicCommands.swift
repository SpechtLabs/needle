import AppCore
import Playback
import SwiftUI

/// Everything that can be done with the pointer is also here, with its key. Nothing here is ever
/// greyed out: the menu may lag behind the model, and a key that's dead for no visible reason is worse than one that does
/// nothing because there's nothing to do. Every item looks at the state when it's used.
struct MusicCommands: Commands {
    var stage: Stage
    var body: some Commands {
        CommandGroup(replacing: .newItem) { Button("New Playlist") { stage.place.newPlaylist() }.keyboardShortcut("n"); DescribeItems(stage: stage) }
        CommandGroup(replacing: .undoRedo) { UndoItem(stage: stage) }
        CommandGroup(after: .textEditing) { FindItems(stage: stage) }
        CommandMenu("Controls") { ControlItems(stage: stage) }
        CommandGroup(before: .toolbar) { ViewItems(stage: stage) }
    }
}

@MainActor private protocol Items { var stage: Stage { get } }
extension Items {
    var model: AppModel? { stage.model }
    var place: Place { stage.place }
    func act(_ body: @escaping @MainActor (AppModel) async -> Void) { if let model { run { await body(model) } } }
}

/// Only where the server has a model to ask.
private struct DescribeItems: View, Items {
    var stage: Stage
    var body: some View {
        if let c = model?.composer, c.isOffered {
            Button("Describe a Playlist…") { place.describe() }.keyboardShortcut("n", modifiers: [.command, .shift])
            if place.draft != nil { Button("Save Draft") { place.saveDraft() }.keyboardShortcut("s") }
        }
    }
}

private struct UndoItem: View, Items {
    var stage: Stage
    var body: some View { Button(model?.steps.last.map { "Undo \($0.name)" } ?? "Undo") { place.undo() }.keyboardShortcut("z") }
}

private struct FindItems: View, Items {
    var stage: Stage
    var body: some View {
        Button("Find a Song") { place.open(.search); place.focus() }.keyboardShortcut("f")
        Button("Add a Song to This List") { place.typeHere() }.keyboardShortcut("l")
        Button("Suggest Songs") { place.suggest() }.keyboardShortcut("j")
    }
}

private struct ControlItems: View, Items {
    var stage: Stage
    var body: some View {
        // Space without a modifier: the system hands it to a text field first.
        Button(model?.isPlaying == true ? "Pause" : "Play") { act { await $0.toggle() } }.keyboardShortcut(.space, modifiers: [])
        Button("Next Song") { act { await $0.next() } }.keyboardShortcut(.rightArrow)
        Button("Previous Song") { act { await $0.previous() } }.keyboardShortcut(.leftArrow)
        Button("Forward 15 Seconds") { act { await $0.seek(to: $0.position() + 15) } }.keyboardShortcut(.rightArrow, modifiers: [.command, .option])
        Button("Back 15 Seconds") { act { await $0.seek(to: max(0, $0.position() - 15)) } }.keyboardShortcut(.leftArrow, modifiers: [.command, .option])
        #if os(macOS)
        Divider()
        Button("Louder") { act { $0.setVolume($0.volume + 0.0625) } }.keyboardShortcut(.upArrow)
        Button("Quieter") { act { $0.setVolume($0.volume - 0.0625) } }.keyboardShortcut(.downArrow)
        Button(model?.volume == 0 ? "Unmute" : "Mute") { act { $0.toggleMute() } }.keyboardShortcut(.downArrow, modifiers: [.command, .option])
        #endif
        if let model, !model.devices.isEmpty || model.controlled != nil { Divider(); Menu("Play On") { DeviceItems.items(model) } }
        Divider()
        Toggle("Shuffle", isOn: Binding { model?.queue.isShuffled ?? false } set: { on in act { await $0.setShuffled(on) } })
        Picker("Repeat", selection: Binding { model?.now.repeat ?? .off } set: { m in act { await $0.setRepeat(m) } }) { Text("Off").tag(Player.Repeat.off); Text("Playlist or Album").tag(Player.Repeat.all); Text("One Song").tag(Player.Repeat.one) }
        Button(model?.currentSong.map { model?.isLoved($0) == true } == true ? "Remove from Favorites" : "Add to Favorites") { act { m in if let s = m.currentSong { m.love([s], !m.isLoved(s)) } } }.keyboardShortcut("l", modifiers: [.command, .shift])
        Button("Clear Queue") { act { await $0.clearAdded() } }
    }
}

private struct ViewItems: View, Items {
    var stage: Stage
    var body: some View {
        Button("Back") { place.goBack() }.keyboardShortcut("[")
        Button("Now Playing") { if place.showsPlayer { place.showsPlayer = false } else { place.open(.nowPlaying) } }.keyboardShortcut("0")
        #if os(macOS)
        Button("Full-Screen Player") { PlayerPage.fillScreen(place) }.keyboardShortcut("f", modifiers: [.command, .shift])
        #endif
        ForEach(Array([("Home", Page.home), ("Search", .search), ("Queue", .upNext), ("Favorites", .favorites), ("Songs", .songs), ("Albums", .albums), ("Artists", .artists), ("Downloaded", .downloaded)].enumerated()), id: \.offset) { i, p in Button(p.0) { place.open(p.1) }.keyboardShortcut(KeyEquivalent(Character("\(i + 1)"))) }
        Divider()
        Button("Look for New Music") { act { await $0.refresh(force: true) } }.keyboardShortcut("r")
        Toggle("Stay Offline", isOn: Binding { model?.prefersOffline ?? false } set: { on in act { await $0.setOffline(on) } })
        Divider()
    }
}
