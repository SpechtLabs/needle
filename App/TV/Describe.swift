import AppCore
import OpenSubsonic
import SwiftUI
import UIKit

// A playlist from a description, said into the remote. The system's text entry takes the words, with its dictation, its
// keyboard and the one on an iPhone nearby.

/// Opens the system's text entry at once, without a field that has to be found first.
struct Talk: UIViewRepresentable {
    struct Call: Equatable { var prompt: String, words = "" }
    @Binding var call: Call?
    /// What was said. Going back says nothing.
    var done: (String) -> Void

    func makeCoordinator() -> Coordinator { Coordinator() }
    func makeUIView(context: Context) -> UITextField {
        let f = UITextField(frame: CGRect(x: 0, y: 0, width: 1, height: 1))
        f.alpha = 0.01; f.delegate = context.coordinator; f.returnKeyType = .done; f.isAccessibilityElement = false
        return f
    }
    func updateUIView(_ f: UITextField, context: Context) {
        let c = context.coordinator
        c.done = { said in call = nil; if let said { done(said) } }
        guard let call, !c.isOn else { return }
        c.isOn = true; f.placeholder = call.prompt; f.text = call.words
        Task { if !f.becomeFirstResponder() { c.isOn = false; self.call = nil } }
    }
    @MainActor final class Coordinator: NSObject, UITextFieldDelegate {
        var isOn = false
        var done: (String?) -> Void = { _ in }
        func textFieldShouldReturn(_ f: UITextField) -> Bool { f.resignFirstResponder(); return true }
        func textFieldDidEndEditing(_ f: UITextField, reason: UITextField.DidEndEditingReason) {
            guard isOn else { return }
            isOn = false
            let said = (f.text ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
            done(reason == .cancelled || said.isEmpty ? nil : said)
        }
    }
}

/// What the text entry asks for.
extension Talk.Call {
    static let new = Talk.Call(prompt: "What’s it for, and what should it sound like?")
    static let change = Talk.Call(prompt: "What should be different?")
}

/// The draft: its sleeves on the left, and its songs on the right as they arrive.
struct DraftScreen: View {
    /// Nil if nothing came of the description, and its words are still there.
    var id: String?
    var go: (Spot) -> Void, say: (String) -> Void
    @Environment(AppModel.self) private var model
    @Environment(\.colorScheme) private var scheme
    @State private var talk: Talk.Call?
    @State private var edge: Ground?
    private enum Part: Hashable { case main, save, change, song(String) }
    @FocusState private var focus: Part?

    var body: some View {
        let c = model.composer
        Group {
            if let d = c.draft(id) { page(d) } else { lost }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        .background { Talk(call: $talk, done: said).frame(width: 1, height: 1) }
        // Closing the text entry, the system picks a row of its own.
        .onChange(of: talk) { _, now in if now == nil { settle() } }
        .onExitCommand { go(.lists) }.onPlayPauseCommand { run { await model.toggle() } }
        .onDisappear { if let id { c.leave(id) } }
        .onChange(of: c.announcement) { _, t in if !t.isEmpty { AccessibilityNotification.Announcement(t).post() } }
    }

    private func said(_ words: String) {
        let c = model.composer
        if let id, let d = c.draft(id), !d.isBlank { if c.isBusy { c.type(words, in: id); say("Another playlist is being written") } else { c.change(id, words) } }
        else if let new = c.compose(words, again: c.draft(id)?.id), new != id { go(.draft(new)) }
    }

    private func settle() { Task { for wait in [300, 500] { try? await Task.sleep(for: .milliseconds(wait)); if talk == nil { focus = .main } } } }

    // MARK: The list

    private func page(_ d: Draft) -> some View {
        let c = model.composer, songs = c.songs(d), albums = model.sleeves(songs), g = (edge ?? .plain).fitting(isDark: scheme == .dark), writes = c.writing == d.id
        return HStack(alignment: .top, spacing: 100) {
            Mosaic(albums: albums).frame(width: 780, height: 780).clipShape(.rect(cornerRadius: 4)).animation(.easeOut(duration: 0.4), value: albums.count)
            VStack(alignment: .leading, spacing: 0) {
                status(d, writes).font(.system(size: 30)).opacity(0.78).monospacedDigit().lineLimit(2).fixedSize(horizontal: false, vertical: true)
                Text(d.name.isEmpty ? "New playlist" : d.name).headline(88).lineLimit(2).minimumScaleFactor(0.6).opacity(d.name.isEmpty ? 0.6 : 1).padding(.top, 10).accessibilityIdentifier("draft")
                Text(about(d)).font(.system(size: 30)).opacity(0.78).lineLimit(3).padding(.top, 14).fixedSize(horizontal: false, vertical: true)
                list(d, songs, writes, g)
                buttons(d, songs, writes, g)
            }
            .frame(maxWidth: .infinity, alignment: .topLeading).frame(height: 780)
        }
        .padding(.leading, 150).padding(.trailing, 110).padding(.top, 150)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        .foregroundStyle(g.ink).background(g.color).animation(.easeOut(duration: 0.4), value: edge).edge(of: albums.first, $edge)
        .defaultFocus($focus, .main)
        // With songs there already, the system would begin with the first of them.
        .task { for wait in [60, 400] { try? await Task.sleep(for: .milliseconds(wait)); if focus == nil || focus == songs.first.map({ .song($0.id) }) { focus = .main } } }
        .onChange(of: writes) { _, now in if !now, focus == nil { focus = .main } }
    }

    @ViewBuilder private func status(_ d: Draft, _ writes: Bool) -> some View {
        let c = model.composer
        if writes {
            TimelineView(.periodic(from: .now, by: 1)) { _ in
                let t = Int((ContinuousClock.now - c.since).components.seconds)
                let doing = c.phase == .reading ? "Reading your library" : d.songIDs.isEmpty || c.phase == .choosing ? "Choosing songs" : c.isFilling ? "\(c.standing(d)), finding more" : c.standing(d)
                Text("\(doing) · \(Say.clock(Double(t)))\(t >= 3 && c.phase != .writing ? c.took.first.map { "\nThe last one took \($0) seconds." } ?? "\nThis takes a moment." : "")")
            }
        } else if d.waits != nil { Text("Starts by itself after the one before it") }
        else if let t = d.trouble { Text(Self.why(t, d)) }
        else if let t = d.turns.last, d.isChanged { Text("Not saved yet · \(t.sentence)") }
        else { Text("Not saved yet · \(c.standing(d))") }
    }
    private func about(_ d: Draft) -> String {
        if d.understood.isEmpty { return "“\(d.waits ?? d.turns.first?.wish ?? d.typed)”" }
        return [d.understood, d.lacks].filter { !$0.isEmpty }.joined(separator: " ")
    }

    private func list(_ d: Draft, _ songs: [Song], _ writes: Bool, _ g: Ground) -> some View {
        ScrollViewReader { r in
            ScrollView {
                LazyVStack(spacing: 0) {
                    ForEach(songs) { s in
                        Button { run { await model.play(d.source, songs, at: songs.firstIndex { $0.id == s.id } ?? 0) } } label: {
                            HStack(spacing: 24) {
                                Cover(album: model.album(of: s)).frame(width: 72, height: 72)
                                VStack(alignment: .leading, spacing: 2) { Text(s.title).font(.system(size: 34, weight: .semibold)).lineLimit(1); Text(s.artist ?? "").font(.system(size: 26)).lineLimit(1).opacity(0.75) }
                                Spacer(minLength: 12)
                                if model.currentSong?.id == s.id, model.queue.source?.id == d.sourceID { Image(systemName: "speaker.wave.2.fill").font(.system(size: 26)).accessibilityLabel("On now") }
                                Text(Say.clock(s.duration ?? 0)).font(.system(size: 26)).monospacedDigit().opacity(0.75)
                            }
                            .padding(.horizontal, 16).frame(height: 96)
                        }
                        .buttonStyle(Inked(ink: g.ink, ground: g.color, corner: 16, isRow: true)).focused($focus, equals: .song(s.id)).id(s.id)
                        .transition(.opacity.combined(with: .offset(y: 16)))
                    }
                }
                .animation(.easeOut(duration: 0.25), value: songs.count)
            }
            .padding(.horizontal, -16).padding(.top, 22).focusSection()
            // The newest song stays in sight while nobody walks through the list.
            .onChange(of: songs.count) { if writes, let last = songs.last, !isInList { withAnimation(.easeOut(duration: 0.25)) { r.scrollTo(last.id, anchor: .bottom) } } }
            .onChange(of: writes) { if !writes, let first = songs.first, !isInList { withAnimation(.easeInOut(duration: 0.5)) { r.scrollTo(first.id, anchor: .top) } } }
        }
        .frame(maxHeight: .infinity)
    }
    private var isInList: Bool { if case .song = focus { true } else { false } }

    private func buttons(_ d: Draft, _ songs: [Song], _ writes: Bool, _ g: Ground) -> some View {
        let c = model.composer, isOn = model.queue.source?.id == d.sourceID, style = Inked(ink: g.ink, ground: g.color, corner: 42)
        return HStack(spacing: 22) {
            if let r = c.rest(of: d) { Button(r == .goOn ? "Go On" : "Try Again") { c.finishRest(of: d) }.buttonStyle(style).focused($focus, equals: .main) }
            else if d.waits != nil { Button("Take It Back") { let w = d.waits ?? ""; c.takeBack(d.id); c.wish = ""; talk = .init(prompt: Talk.Call.new.prompt, words: w) }.buttonStyle(style).focused($focus, equals: .main) }
            // While it's on, the player is one press away. The play button on the remote pauses.
            else { Button(isOn ? "Show Player" : "Play", systemImage: "play.fill") { if isOn { go(.player) } else { run { await model.play(d.source, songs) } } }.buttonStyle(style).focused($focus, equals: .main).disabled(songs.isEmpty && !writes) }
            if writes { Button("Stop") { c.stop() }.buttonStyle(style).focused($focus, equals: .save) }
            else {
                if c.canSave(d) { Button("Save") { save(d) }.buttonStyle(style).focused($focus, equals: .save) }
                if !d.isBlank, c.isPossible { Button("Change It", systemImage: "mic") { talk = .change }.buttonStyle(style).focused($focus, equals: .change) }
            }
        }
        .padding(.top, 26).focusSection()
    }
    private func save(_ d: Draft) {
        guard let list = model.composer.saveDraft(d.id) else { return }
        say("Saved to your playlists"); go(.list(list))
    }

    // MARK: Nothing came of it

    private var lost: some View {
        let c = model.composer, t = c.trouble
        return VStack(alignment: .leading, spacing: 30) {
            Text(t == nil ? "This list is gone" : "No playlist this time").headline(104)
            Text(t.map { Self.why($0, nil) } ?? "It was saved or discarded.").font(.system(size: 34)).foregroundStyle(.secondary)
            if t != nil { Text("“\(c.wish)”").font(.system(size: 40)).lineLimit(5) }
            HStack(spacing: 22) {
                if t != nil { Button("Try Again") { said(c.wish) }.buttonStyle(Inked(ink: .primary, ground: .page, corner: 42)).focused($focus, equals: .main) }
                Button("Say It Again", systemImage: "mic") { talk = .init(prompt: Talk.Call.new.prompt, words: c.wish) }.buttonStyle(Inked(ink: .primary, ground: .page, corner: 42)).focused($focus, equals: .change)
            }
            .padding(.top, 10)
        }
        .frame(maxWidth: 1300, maxHeight: .infinity, alignment: .leading).padding(.leading, 150).frame(maxWidth: .infinity, alignment: .leading).background(Color.page)
        .defaultFocus($focus, .main)
    }

    /// Why there's nothing, or less than asked for.
    static func why(_ t: Draft.Trouble, _ d: Draft?) -> String {
        if t.did, let d { return "Broke off after \(Say.count(d.songIDs.count, "song")). What’s there stays." }
        return switch t.kind {
        case .nothing: t.lacks.isEmpty ? "Nothing in your library fits that." : t.lacks
        case .budget: "The model’s budget is used up for now."
        case .busy: "The model is busy. Try again in a moment."
        case .slow: "The model took too long."
        case .away, .offline: "The server can’t reach the model right now."
        case .refused: "The model didn’t want to do this one. Say it in other words."
        case .large: "Your library is too large for the model."
        default: "It broke off before the first song."
        }
    }
}

/// A button in the colours of the sleeve: pale, and full ink with the focus.
private struct Inked: ButtonStyle {
    var ink: Color, ground: Color, corner: Double
    var isRow = false
    @Environment(\.isFocused) private var isFocused
    @Environment(\.isEnabled) private var isEnabled
    func makeBody(configuration c: Configuration) -> some View {
        Group { if isRow { c.label } else { c.label.font(.system(size: 32, weight: .semibold)).lineLimit(1).fixedSize().padding(.horizontal, 42).frame(height: 84) } }
            .foregroundStyle(isFocused ? ground : ink.opacity(isEnabled ? 1 : 0.45)).background(isFocused ? ink : isRow ? .clear : ink.opacity(0.16), in: .rect(cornerRadius: corner))
            .opacity(c.isPressed ? 0.8 : 1).animation(.easeOut(duration: 0.12), value: isFocused)
    }
}
