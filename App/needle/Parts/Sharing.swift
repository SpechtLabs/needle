import AppCore
import SwiftUI

/// Sharing a playlist, what somebody may do with one that was shared with them, and how they let go of it.
struct SharingSheet: View {
    var what: Place.Sharing
    @Environment(AppModel.self) private var model
    @Environment(Place.self) private var place
    @Environment(\.dynamicTypeSize) private var type
    @State private var height = 420.0

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 20) {
                if let p = model.list(what.id) {
                    switch what {
                    case .leave where p.from != nil: Leaving(playlist: p)
                    case _ where p.from != nil: Given(playlist: p)
                    default: Giving(playlist: p)
                    }
                } else { title("It's gone"); Text("The playlist was deleted, or isn't shared with you any longer.").foregroundStyle(.secondary) }
            }
            .frame(maxWidth: .infinity, alignment: .leading).padding(24)
            .onGeometryChange(for: Double.self) { $0.size.height } action: { height = $0 }
        }
        .scrollBounceBehavior(.basedOnSize)
        .overlay(alignment: .topTrailing) {
            Button("Close", systemImage: "xmark") { place.sharing = nil }.labelStyle(.iconOnly).font(.system(size: 13, weight: .bold)).frame(width: 32, height: 32).background(Color.fill, in: .circle).frame(width: 44, height: 44).contentShape(.rect).buttonStyle(.plain)
                .keyboardShortcut(.cancelAction).padding(.top, 17).padding(.trailing, 14)
        }
        #if os(macOS)
        .frame(width: 400, height: min(height, 620)).background(Color.page)
        #else
        .presentationDetents(type.isAccessibilitySize ? [.large] : [.height(height + 12), .large]).presentationBackground(Color.page).presentationDragIndicator(.visible).presentationSizing(.form)
        #endif
    }
    private func title(_ t: String) -> some View { SheetTitle(text: t) }
}

private struct SheetTitle: View {
    var text: String
    var body: some View { Text(text).headline(26).fixedSize(horizontal: false, vertical: true).padding(.trailing, 44).accessibilityAddTraits(.isHeader) }
}
private struct Head3: View {
    var text: String
    var body: some View { Text(text).font(.subheadline.weight(.semibold)).foregroundStyle(.secondary).accessibilityAddTraits(.isHeader) }
}
/// Wide, for what the sheet is about, or quiet, for what ends something.
private struct WideButton: ButtonStyle {
    var isMain = false
    @Environment(\.isEnabled) private var isEnabled
    func makeBody(configuration c: Configuration) -> some View {
        c.label.fontWeight(.semibold).multilineTextAlignment(.center).padding(.horizontal, 16).padding(.vertical, 8).frame(maxWidth: .infinity, minHeight: 48)
            .foregroundStyle(isMain ? AnyShapeStyle(Color.page) : AnyShapeStyle(Color.ends)).background(isMain ? AnyShapeStyle(.primary) : AnyShapeStyle(Color.fill), in: .capsule)
            .opacity(!isEnabled ? 0.4 : c.isPressed ? 0.7 : 1).contentShape(.capsule)
    }
}
private extension Color { static let ends = Color(light: 0xB3261E, dark: 0xFF9C8F) }

/// Somebody, with what they can do and what can be done about it.
private struct PersonLine<End: View>: View {
    var person: Person, says: String
    @ViewBuilder var end: () -> End
    var body: some View {
        HStack(spacing: 12) {
            Face(person: person).accessibilityHidden(true)
            VStack(alignment: .leading, spacing: 1) { Text(person.name).fontWeight(.semibold); Text(says).font(.footnote).foregroundStyle(.secondary).monospacedDigit() }.accessibilityElement(children: .combine)
            Spacer(minLength: 8)
            end()
        }
        .frame(minHeight: 48)
    }
}

private struct Roles: View {
    var names: String, isOne: Bool
    var role: Shares.Role
    var pick: (Shares.Role) -> Void
    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            Head3(text: "What \(names) can do")
            VStack(spacing: 0) {
                row(.listen, "Listen", "\(isOne ? "Sees" : "See") every song you add")
                Rectangle().fill(Color.hair).frame(height: 1)
                row(.add, "Listen and add songs", "Can take out only what \(isOne ? names : "they") added")
            }
            .background(Color.fill, in: .rect(cornerRadius: 16))
        }
    }
    private func row(_ r: Shares.Role, _ name: String, _ under: String) -> some View {
        Button { pick(r) } label: {
            HStack(spacing: 12) {
                VStack(alignment: .leading, spacing: 2) { Text(name).fontWeight(.semibold); Text(under).font(.footnote).foregroundStyle(.secondary) }.multilineTextAlignment(.leading)
                Spacer(minLength: 0)
                Image(systemName: role == r ? "checkmark.circle.fill" : "circle").font(.title3).foregroundStyle(role == r ? AnyShapeStyle(.primary) : AnyShapeStyle(.tertiary))
            }
            .padding(.horizontal, 16).padding(.vertical, 11).frame(minHeight: 60).contentShape(.rect)
        }
        .buttonStyle(.plain).accessibilityAddTraits(role == r ? .isSelected : [])
    }
}

/// The owner's side: who has it, and who could.
private struct Giving: View {
    var playlist: SavedPlaylist
    @Environment(AppModel.self) private var model
    @Environment(Place.self) private var place
    @State private var chosen: Set<String>?
    @State private var role = Shares.Role.add
    /// Whose permission is open to be changed.
    @State private var changes: String?
    @State private var isBusy = false
    var body: some View {
        let has = model.sharedWith(playlist), others = model.people.filter { p in !has.contains { $0.user == p.user } }
        // With one person there's nothing to choose.
        let on = chosen ?? (has.isEmpty && others.count == 1 ? [others[0].user] : []), to = others.filter { on.contains($0.user) }, names = Say.and(to.map(\.name))
        SheetTitle(text: "Share “\(playlist.name)”")
        if !has.isEmpty {
            VStack(alignment: .leading, spacing: 8) {
                Head3(text: "Shared with")
                ForEach(has) { m in
                    PersonLine(person: m.person, says: m.role == .listen ? "Listens" : "Can add songs" + (m.added > 0 ? " · \(m.added) so far" : "")) {
                        Button(changes == m.user ? "Done" : "Change") { withAnimation(.easeOut(duration: 0.2)) { changes = changes == m.user ? nil : m.user } }.font(.subheadline.weight(.semibold)).buttonStyle(.plain).padding(.horizontal, 14).frame(minHeight: 34).background(Color.fill, in: .capsule).contentShape(.capsule).accessibilityLabel("Change what \(m.name) can do")
                    }
                    if changes == m.user {
                        VStack(alignment: .leading, spacing: 14) {
                            Roles(names: m.name, isOne: true, role: m.role) { r in work { await model.share(playlist, with: m.person, role: r) } }
                            Button("Stop Sharing with \(m.name)") { work { if await model.stopSharing(playlist, with: m.person), has.count == 1 { place.sharing = nil; place.say("No longer shared with \(m.name)") } } }.buttonStyle(WideButton())
                            Text("It goes from \(m.name)'s needle within half a minute. Songs \(m.name) added stay until you take them out.").font(.footnote).foregroundStyle(.secondary)
                        }
                        .padding(.bottom, 10)
                    }
                }
            }
        }
        if !others.isEmpty {
            VStack(alignment: .leading, spacing: 8) {
                Head3(text: has.isEmpty ? "With" : "And with")
                Flow {
                    ForEach(others) { p in
                        let isOn = on.contains(p.user)
                        Button { var c = on; if c.remove(p.user) == nil { c.insert(p.user) }; withAnimation(.easeOut(duration: 0.15)) { chosen = c } } label: {
                            HStack(spacing: 9) { Face(person: p, size: 32).accessibilityHidden(true); Text(p.name).fontWeight(.semibold); if isOn { Image(systemName: "checkmark").font(.footnote.weight(.bold)) } }
                                .padding(.leading, 6).padding(.trailing, 16).frame(minHeight: 44).foregroundStyle(isOn ? Color.page : .primary).background(isOn ? AnyShapeStyle(.primary) : AnyShapeStyle(Color.fill), in: .capsule).contentShape(.capsule)
                        }
                        .buttonStyle(.plain).accessibilityAddTraits(isOn ? .isSelected : [])
                    }
                }
            }
            if !to.isEmpty {
                Roles(names: names, isOne: to.count == 1, role: role) { role = $0 }
                Button("Share with \(names)") {
                    work { for p in to { guard await model.share(playlist, with: p, role: role) else { return } }; place.sharing = nil; place.say("Shared with \(names)") }
                }
                .buttonStyle(WideButton(isMain: true))
            }
        }
        if has.isEmpty, others.isEmpty { Text("Nobody else has opened needle on this server yet. Once they have, they stand here.").foregroundStyle(.secondary) }
        else { Text(model.notice.flatMap { Date.now.timeIntervalSince($0.at) < 8 ? $0.text : nil } ?? "It stays your playlist. You can stop sharing at any time.").font(.footnote).foregroundStyle(.secondary) }
    }
    private func work(_ body: @escaping () async -> Void) { guard !isBusy else { return }; isBusy = true; run { await body(); isBusy = false } }
}

/// What somebody who got it may know and do.
private struct Given: View {
    var playlist: SavedPlaylist
    @Environment(Place.self) private var place
    var body: some View {
        if let f = playlist.from {
            SheetTitle(text: "“\(playlist.name)” is \(f.owner.name)'s")
            PersonLine(person: f.owner, says: f.role == .add ? "Lets you add songs, and take out the ones you added" : "Lets you listen") { EmptyView() }
            Button("Remove from My Playlists") { withAnimation { place.sharing = .leave(playlist.id) } }.buttonStyle(WideButton())
        }
    }
}

private struct Leaving: View {
    var playlist: SavedPlaylist
    @Environment(AppModel.self) private var model
    @Environment(Place.self) private var place
    @State private var isBusy = false
    var body: some View {
        let owner = playlist.from?.owner.name ?? ""
        SheetTitle(text: "Remove “\(playlist.name)”?")
        Text("It goes from your playlists on all your devices. \(owner) keeps the playlist, with the songs you added.").fixedSize(horizontal: false, vertical: true)
        VStack(spacing: 0) {
            row("Remove from My Playlists", "\(owner) can share it with you again", ends: true) { leave(copies: false) }
            Rectangle().fill(Color.hair).frame(height: 1)
            row("Keep a Copy of My Own", "Yours to change, and no longer in step with \(owner)") { leave(copies: true) }
        }
        .background(Color.fill, in: .rect(cornerRadius: 16)).disabled(isBusy)
    }
    private func row(_ name: String, _ under: String, ends: Bool = false, _ act: @escaping () -> Void) -> some View {
        Button(action: act) {
            VStack(alignment: .leading, spacing: 2) { Text(name).fontWeight(.semibold).foregroundStyle(ends ? Color.ends : .primary); Text(under).font(.footnote).foregroundStyle(.secondary) }
                .multilineTextAlignment(.leading).padding(.horizontal, 16).padding(.vertical, 11).frame(maxWidth: .infinity, minHeight: 60, alignment: .leading).contentShape(.rect)
        }
        .buttonStyle(.plain)
    }
    private func leave(copies: Bool) {
        isBusy = true
        let songs = model.songs(playlist)
        run {
            guard await model.leave(playlist) else { isBusy = false; return }
            place.sharing = nil
            let copy = copies ? model.makePlaylist(playlist.name, songs) : nil
            place.left(.playlist(playlist.id), for: copy.map { .playlist($0.id) })
            place.say(copies ? "This one is yours" : "Removed \(playlist.name)")
        }
    }
}

/// One after the other, and on the next line when there's no more room.
private struct Flow: Layout {
    var gap = 8.0
    func sizeThatFits(proposal p: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize { lay(subviews, p.width ?? .infinity).size }
    func placeSubviews(in b: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        for (v, at) in zip(subviews, lay(subviews, b.width).places) { v.place(at: CGPoint(x: b.minX + at.x, y: b.minY + at.y), proposal: ProposedViewSize(width: b.width, height: nil)) }
    }
    private func lay(_ all: Subviews, _ width: Double) -> (places: [CGPoint], size: CGSize) {
        var x = 0.0, y = 0.0, tall = 0.0, wide = 0.0, out: [CGPoint] = []
        for v in all {
            let s = v.sizeThatFits(.init(width: width, height: nil))
            if x > 0, x + s.width > width { x = 0; y += tall + gap; tall = 0 }
            out.append(CGPoint(x: x, y: y)); x += s.width + gap; tall = max(tall, s.height); wide = max(wide, x - gap)
        }
        return (out, CGSize(width: wide, height: y + tall))
    }
}

extension View {
    func sharingSheet(isOn: Bool = true) -> some View { modifier(ShowsSharing(isOn: isOn)) }
}
private struct ShowsSharing: ViewModifier {
    var isOn: Bool
    @Environment(Place.self) private var place
    func body(content: Content) -> some View {
        // One sheet for all of its contents, so that going from one to the other doesn't close it.
        content.sheet(isPresented: Binding { isOn && place.sharing != nil } set: { if !$0 { place.sharing = nil } }) { if let s = place.sharing { SharingSheet(what: s) } }
    }
}

/// Who has it, or whose it is. Nothing where it can't be shared.
struct ShareButton: View {
    var playlist: SavedPlaylist
    @Environment(AppModel.self) private var model
    @Environment(Place.self) private var place
    var body: some View {
        if let name = model.shareLabel(playlist) { Button(name, systemImage: "person.2") { place.sharing = .share(playlist.id) }.help(model.company(playlist) ?? name) }
    }
}
extension AppModel {
    func shareLabel(_ p: SavedPlaylist) -> String? { p.from.map { "Shared by \($0.owner.name)" } ?? (canShare(p) || !sharedWith(p).isEmpty ? sharedWith(p).isEmpty ? "Share" : "Sharing" : nil) }
}
