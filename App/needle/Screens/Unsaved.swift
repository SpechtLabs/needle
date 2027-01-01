import AppCore
import OpenSubsonic
import SwiftUI

// Playlists that were written and not saved yet. Nothing saves them by itself, so they stay in sight until somebody does,
// or discards them.

struct DraftMenu: View {
    var draft: Draft
    @Environment(AppModel.self) private var model
    @Environment(Place.self) private var place
    var body: some View {
        let songs = model.composer.songs(draft)
        if !songs.isEmpty { Button("Play", systemImage: "play") { run { await model.play(draft.source, songs) } } }
        if model.composer.canSave(draft) { Button("Save", systemImage: "checkmark") { place.saveDraft(draft.id) } }
        Button("Discard Draft", systemImage: "trash", role: .destructive) { place.discardDraft(draft.id) }
    }
}

/// All of them with their sleeves, each a step away.
struct Unsaved: View {
    var title: String
    /// The button saves. Otherwise it plays where there's room for only one.
    var saves = false
    @Environment(AppModel.self) private var model
    var body: some View {
        let all = model.composer.unsaved
        if !all.isEmpty {
            VStack(alignment: .leading, spacing: 0) {
                Text(title).font(.title3.weight(.bold)).padding(.bottom, 4).accessibilityAddTraits(.isHeader)
                ForEach(all) { UnsavedRow(draft: $0, saves: saves) }
            }
        }
    }
}

private struct UnsavedRow: View {
    var draft: Draft
    var saves: Bool
    @Environment(AppModel.self) private var model
    @Environment(Place.self) private var place
    @Environment(\.dynamicTypeSize) private var type
    private var isBroad: Bool { !place.isPhone }
    private var wish: String { draft.turns.first?.wish ?? "" }
    var body: some View {
        let c = model.composer, songs = c.songs(draft), isLarge = type.isAccessibilitySize
        (isLarge ? AnyLayout(VStackLayout(alignment: .leading, spacing: 10)) : AnyLayout(HStackLayout(spacing: 10))) {
            Button { place.open(.draft(draft.id)) } label: {
                HStack(spacing: 14) {
                    Group { if songs.isEmpty { Rectangle().fill(Color.fill).overlay { Image(systemName: "pencil.line").font(.title3).foregroundStyle(.secondary) } } else { Mosaic(albums: model.sleeves(songs)) } }
                        .frame(width: 58, height: 58).clipShape(.rect(cornerRadius: 4))
                    VStack(alignment: .leading, spacing: 2) {
                        Text(draft.label).fontWeight(.semibold).lineLimit(isLarge ? 3 : 2)
                        // Two lists from like words are told apart by what was asked for.
                        if isBroad, !isLarge, !wish.isEmpty, draft.label != wish { Text("“\(wish)”").font(.subheadline).foregroundStyle(.secondary).lineLimit(1) }
                        Text(c.standing(draft)).font(.subheadline).foregroundStyle(.secondary).monospacedDigit().lineLimit(2)
                    }
                    .multilineTextAlignment(.leading)
                    Spacer(minLength: 0)
                }
                .frame(maxWidth: .infinity, alignment: .leading).contentShape(.rect)
            }
            .buttonStyle(.plain).accessibilityElement(children: .combine).accessibilityIdentifier("unsaved")
            HStack(spacing: 8) { buttons(songs) }
        }
        .padding(.vertical, 10).overlay(alignment: .bottom) { Rectangle().fill(Color.hair).frame(height: 1) }
        .contextMenu { DraftMenu(draft: draft) }
    }
    @ViewBuilder private func buttons(_ songs: [Song]) -> some View {
        let c = model.composer, both = isBroad
        if let r = c.rest(of: draft) { Button(r == .goOn ? "Go On" : "Retry") { c.finishRest(of: draft); place.open(.draft(draft.id)) }.buttonStyle(Small()).accessibilityLabel("\(r == .goOn ? "Go on with" : "Retry") \(draft.label)") }
        else if c.canSave(draft) {
            if both || !saves { PlayDraft(draft: draft, songs: songs).buttonStyle(Small()).labelStyle(OneOf(isIcon: !both)) }
            if both || saves { Button("Save") { place.saveDraft(draft.id) }.buttonStyle(Small(isPrimary: both)).accessibilityLabel("Save \(draft.label)") }
        }
    }
}
private struct OneOf: LabelStyle { var isIcon: Bool; func makeBody(configuration c: Configuration) -> some View { if isIcon { c.icon } else { c.title } } }

/// Puts it on, or pauses it when it's on.
private struct PlayDraft: View {
    var draft: Draft, songs: [Song]
    @Environment(AppModel.self) private var model
    var body: some View {
        let isOn = model.queue.source?.id == draft.sourceID, plays = isOn && model.isPlaying
        Button(plays ? "Pause" : "Play", systemImage: plays ? "pause.fill" : "play.fill") { run { if isOn { await model.toggle() } else { await model.play(draft.source, songs) } } }
            .accessibilityLabel("\(plays ? "Pause" : "Play") \(draft.label)")
    }
}

/// A button at the end of a row.
private struct Small: ButtonStyle {
    var isPrimary = false
    #if os(macOS)
    private static let height = 28.0, side = 13.0
    #else
    private static let height = 38.0, side = 16.0
    #endif
    func makeBody(configuration c: Configuration) -> some View {
        c.label.font(.callout.weight(.semibold)).lineLimit(1).fixedSize().padding(.horizontal, Self.side).frame(minHeight: Self.height)
            .foregroundStyle(isPrimary ? Color.page : .primary).background(isPrimary ? AnyShapeStyle(.primary) : AnyShapeStyle(Color.fill), in: .capsule)
            .opacity(c.isPressed ? 0.7 : 1).padding(.vertical, 3).contentShape(.rect)
    }
}

/// On Home, above everything else: the newest one.
struct UnsavedCard: View {
    @Environment(AppModel.self) private var model
    @Environment(Place.self) private var place
    @Environment(\.colorScheme) private var scheme
    @Environment(\.isBroad) private var isBroad
    @Environment(\.dynamicTypeSize) private var type
    @State private var edge: Ground?
    var body: some View {
        let c = model.composer
        if let d = c.unsaved.first(where: { !$0.songIDs.isEmpty }) ?? c.unsaved.first {
            let songs = c.songs(d), albums = model.sleeves(songs), g = (edge ?? .plain).fitting(isDark: scheme == .dark), isTall = !isBroad || type.isAccessibilitySize
            (isTall ? AnyLayout(VStackLayout(alignment: .leading, spacing: 14)) : AnyLayout(HStackLayout(spacing: 18))) {
                Button { place.open(.draft(d.id)) } label: {
                    HStack(spacing: 16) {
                        Mosaic(albums: albums).frame(width: 100, height: 100).clipShape(.rect(cornerRadius: 6))
                        VStack(alignment: .leading, spacing: 4) {
                            Text("Not saved yet").font(.footnote.weight(.medium)).opacity(0.75)
                            Text(d.label).headline(26).lineLimit(2).minimumScaleFactor(0.8).multilineTextAlignment(.leading)
                            Text(c.standing(d)).font(.subheadline).opacity(0.75).monospacedDigit().multilineTextAlignment(.leading)
                        }
                        Spacer(minLength: 0)
                    }
                    .frame(maxWidth: .infinity, alignment: .leading).contentShape(.rect)
                }
                .buttonStyle(.plain).accessibilityElement(children: .combine).accessibilityIdentifier("unsaved-card")
                if let r = c.rest(of: d) { Button(r == .goOn ? "Go On" : "Retry") { c.finishRest(of: d); place.open(.draft(d.id)) }.buttonStyle(BigButton(ink: g.ink, ground: g.color, isPrimary: true)).frame(maxWidth: isTall ? .infinity : 130) }
                else if c.canSave(d) {
                    HStack(spacing: 10) {
                        PlayDraft(draft: d, songs: songs).buttonStyle(BigButton(ink: g.ink, ground: g.color, isPrimary: true))
                        Button("Save") { place.saveDraft(d.id) }.buttonStyle(BigButton(ink: g.ink, ground: g.color, isPrimary: false))
                    }
                    .frame(maxWidth: isTall ? .infinity : 240)
                }
            }
            .padding(16).foregroundStyle(g.ink).background(g.color, in: .rect(cornerRadius: 22))
            .contextMenu { DraftMenu(draft: d) }
            .padding(.horizontal, Fit.side).padding(.top, 6).padding(.bottom, 14).edge(of: albums.first, $edge).animation(.easeOut(duration: 0.3), value: edge)
        }
    }
}

/// On Home: the way to the others that aren't saved, and to a new one.
struct DescribeLine: View {
    @Environment(AppModel.self) private var model
    @Environment(Place.self) private var place
    var body: some View {
        let c = model.composer, more = c.unsaved.count - 1
        if c.isPossible || more > 0 {
            VStack(spacing: 0) {
                Rectangle().fill(Color.hair).frame(height: 1)
                // Wider devices have them in the sidebar as well.
                if more > 0 { line("square.stack", "\(more) more not saved", isOld: true) { if place.isPhone { place.paths[.playlists] = []; place.tab = .playlists } else { place.open(.playlists) } } }
                if c.isPossible { line("pencil.line", "Describe a playlist", isOld: false) { place.describe() }.accessibilityIdentifier("describe-line") }
            }
            .padding(.horizontal, Fit.side).padding(.top, 20)
        }
    }
    private func line(_ symbol: String, _ name: String, isOld: Bool, _ act: @escaping () -> Void) -> some View {
        Button(action: act) {
            HStack(spacing: 12) {
                Image(systemName: symbol).foregroundStyle(.secondary).frame(width: 24)
                Text(name).multilineTextAlignment(.leading)
                Spacer(minLength: 8)
                if isOld { Image(systemName: "chevron.right").font(.footnote.weight(.semibold)).foregroundStyle(.secondary) }
            }
            .frame(maxWidth: .infinity, minHeight: 54, alignment: .leading).contentShape(.rect).overlay(alignment: .bottom) { Rectangle().fill(Color.hair).frame(height: 1) }
        }
        .buttonStyle(.plain).accessibilityElement(children: .combine)
    }
}

#if os(iOS)
/// Says where a list stays that somebody just went away from, and saves it from there.
struct Kept: View {
    var draft: Draft
    @Environment(AppModel.self) private var model
    @Environment(Place.self) private var place
    var body: some View {
        HStack(spacing: 12) {
            Button { place.open(.draft(draft.id)) } label: {
                HStack(spacing: 12) {
                    Mosaic(albums: model.sleeves(model.composer.songs(draft))).frame(width: 44, height: 44).clipShape(.rect(cornerRadius: 4))
                    VStack(alignment: .leading, spacing: 1) { Text(draft.label).font(.subheadline.weight(.semibold)).lineLimit(1); Text("Not saved, kept in Playlists").font(.footnote).foregroundStyle(.secondary).lineLimit(2) }
                    Spacer(minLength: 0)
                }
                .contentShape(.rect)
            }
            .buttonStyle(.plain).accessibilityElement(children: .combine).accessibilityHint("Opens it")
            Button("Save") { place.saveDraft(draft.id) }.buttonStyle(Small(isPrimary: true))
        }
        .padding(.horizontal, 12).padding(.vertical, 8).frame(maxWidth: 460)
        .background { RoundedRectangle(cornerRadius: 20).fill(Color.page).stroke(Color.hair).shadow(color: .black.opacity(0.18), radius: 14, y: 4) }
        .padding(.horizontal, 20).padding(.bottom, 10)
    }
}
#endif
