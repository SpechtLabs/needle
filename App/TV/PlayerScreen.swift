import AppCore
import OpenSubsonic
import SwiftUI

/// The sleeve, on its own colour. Left and right skip, up leads to the playlists, down to what's next.
struct PlayerScreen: View {
    var go: (Spot) -> Void, say: (String) -> Void
    @Environment(AppModel.self) private var model
    @Environment(\.colorScheme) private var scheme
    @Environment(\.accessibilityVoiceOverEnabled) private var hasVoiceOver
    @Environment(\.accessibilitySwitchControlEnabled) private var hasSwitches
    @State private var ground: Ground?
    /// Awake with the controls, bare after five seconds, resting after three minutes.
    @State private var rest = 0
    @State private var touched = 0
    @State private var lit: RemoteKeys.Key?
    @State private var winding: (at: Double, by: Double)?
    @State private var winder: Task<Void, Never>?
    @State private var showsMenu = false

    private var isBare: Bool { rest > 0 && model.isPlaying && winding == nil && !showsMenu && !needsButtons }
    /// Somebody who can't see the ring, or presses with one switch, gets real buttons instead.
    private var needsButtons: Bool { hasVoiceOver || hasSwitches || UserDefaults.standard.bool(forKey: "buttons") }

    var body: some View {
        let g = (ground ?? Grounds.of(model.currentAlbum) ?? .plain).fitting(isDark: scheme == .dark)
        ZStack {
            g.color
            if let s = model.currentSong {
                if rest == 2, !showsMenu, !needsButtons { Resting(song: s, ground: ground ?? .plain) } else { page(s, g) }
            }
            if !needsButtons, !showsMenu { RemoteKeys(takesBack: { rest == 2 || Date.now < stirred.addingTimeInterval(2) }, act: key) }
            if showsMenu, let s = model.currentSong { NowMenu(song: s, say: say) { showsMenu = false; wake() } }
        }
        .ignoresSafeArea()
        .edge(of: model.currentAlbum, $ground)
        .animation(.easeOut(duration: 0.3), value: isBare).animation(.easeInOut(duration: 1), value: rest == 2).animation(.easeInOut(duration: 0.4), value: model.currentAlbum?.id)
        .task(id: touched) {
            if touched == 0, UserDefaults.standard.bool(forKey: "resting") { rest = 2; return }
            try? await Task.sleep(for: .seconds(5)); guard !Task.isCancelled else { return }; rest = 1
            try? await Task.sleep(for: .seconds(175)); guard !Task.isCancelled else { return }; rest = 2
        }
        .onDisappear { winder?.cancel() }
    }

    private func page(_ s: Song, _ g: Ground) -> some View {
        HStack(alignment: .top, spacing: 100) {
            Cover(album: model.currentAlbum, size: .full).frame(width: 780, height: 780).id(model.currentAlbum?.id).transition(.opacity)
            VStack(alignment: .leading, spacing: 0) {
                from.opacity(isBare ? 0 : 1)
                Spacer(minLength: 0)
                VStack(alignment: .leading, spacing: 16) {
                    Text(s.title).headline(Self.size(s.title)).lineLimit(3).minimumScaleFactor(0.6).lineSpacing(-8).accessibilityIdentifier("title")
                    Text(s.artist ?? "").font(.system(size: 46, weight: .medium)).lineLimit(1).opacity(0.7)
                }
                Spacer(minLength: 0)
                Ticks {
                    let at = winding?.at ?? model.position(), length = s.duration ?? 0
                    VStack(spacing: 12) {
                        Line(at: at, length: length, height: isBare ? 4 : winding == nil ? 6 : 10, ink: g.ink)
                        HStack { Text(Say.clock(at)); Spacer(); Text("-" + Say.clock(length - at)) }.overlay { Text(sound).font(.system(size: 24)).lineLimit(1).padding(.horizontal, 110) }
                            .font(.system(size: 27)).monospacedDigit().opacity(isBare ? 0 : 0.7)
                    }
                    .accessibilityElement().accessibilityLabel("Position").accessibilityValue("\(Say.clock(at)) of \(Say.clock(length))")
                }
                Group {
                    if needsButtons { Controls(ground: g, go: go) { showsMenu = true } } else {
                        HStack(spacing: 44) { Ring(isPlaying: model.isPlaying, lit: lit, ground: g).frame(width: 230, height: 230); around }
                    }
                }
                .frame(height: 230).padding(.top, 34).opacity(isBare ? 0 : 1)
            }
            .frame(width: 740, height: 780, alignment: .topLeading)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity).foregroundStyle(g.ink)
    }

    /// Short titles are large. A sign from China or Japan takes about the room of two letters and a half.
    static func size(_ t: String) -> Double {
        let w = t.unicodeScalars.reduce(0.0) { $0 + ($1.value > 0x2E80 ? 2.4 : 1) }
        return w <= 10 ? 150 : w <= 13 ? 124 : w <= 28 ? 100 : 72
    }

    private var from: some View {
        VStack(alignment: .leading, spacing: 4) {
            let q = model.queue, isAdded = q.current?.isAdded == true
            Text(model.isPlaying ? "Playing from" : "Paused in").font(.system(size: 28)).opacity(0.7)
            HStack(spacing: 10) {
                Text(isAdded ? "The queue" : q.source?.title ?? "").fontWeight(.semibold).lineLimit(1)
                if !isAdded, let n = place { Text("· \(n.at) of \(n.of)").opacity(0.7).monospacedDigit() }
            }
            .font(.system(size: 36))
        }
    }
    private var place: (at: Int, of: Int)? {
        let q = model.queue, before = q.played.count { !$0.isAdded }
        return q.current == nil ? nil : (before + 1, before + 1 + q.rest.count)
    }

    private var sound: String {
        guard let p = model.soundPath else { return "" }
        guard p.isOutputChanged, let r = model.output?.rate, model.output?.kind != .airPlay, model.output?.kind != .bluetooth else { return p.line }
        return "\(p.line) · played at \(SoundPath.khz(r))"
    }

    private var around: some View {
        VStack(alignment: .leading, spacing: 0) {
            Label("Playlists", systemImage: "chevron.up").font(.system(size: 32, weight: .semibold))
            Spacer()
            HStack(alignment: .top, spacing: 18) {
                Image(systemName: "chevron.down").font(.system(size: 28, weight: .semibold)).frame(width: 34).padding(.top, 5)
                VStack(alignment: .leading, spacing: 3) {
                    if let e = model.queue.upcoming.first, let n = model.catalogue.song(e.songID) {
                        Text(e.isAdded ? "Next, from the queue" : "Next").font(.system(size: 26)).opacity(0.7)
                        Text(n.title).font(.system(size: 38, weight: .semibold)).lineLimit(1)
                        Text([n.artist, model.queue.added.count > 1 ? "\(model.queue.added.count) queued" : nil].compactMap(\.self).joined(separator: " · ")).font(.system(size: 28)).lineLimit(1).opacity(0.7)
                    } else {
                        Text("Next").font(.system(size: 26)).opacity(0.7)
                        Text(ending).font(.system(size: 34, weight: .semibold))
                    }
                }
            }
        }
        .labelStyle(Tight()).padding(.vertical, 14)
    }
    /// What comes when no song is left.
    private var ending: String { switch model.now.repeat { case .off: "Nothing. The music stops here"; case .all: "From the start again"; case .one: "This song again" } }
    private struct Tight: LabelStyle { func makeBody(configuration c: Configuration) -> some View { HStack(spacing: 18) { c.icon.frame(width: 34); c.title } } }

    // MARK: The remote

    private func wake() { rest = 0; touched += 1 }

    private func key(_ e: RemoteKeys.Event) {
        let wasResting = rest == 2
        switch e {
        // A thumb on the surface brings the controls back and changes nothing.
        case .touch: if rest == 2 { stirred = .now }; if rest > 0 { wake() }
        // From the resting picture, Back leads to the player and not out of needle.
        case .down(.back): wake()
        case .down(let k):
            if wasResting, k != .playPause { asleep = k; wake(); return }
            if !wasResting { wake() }
            withAnimation(.easeOut(duration: 0.08)) { lit = k }
        case .held(let k):
            guard asleep == nil else { return }
            switch k { case .left: wind(-1); case .right: wind(1); case .centre: showsMenu = true; lit = nil; default: break }
        case .up(let k, let isShort):
            withAnimation(.easeOut(duration: 0.25)) { lit = nil }
            // The press that woke the screen did just that.
            if asleep != nil { asleep = nil; return }
            if let w = winding { winder?.cancel(); run { await model.seek(to: w.at); winding = nil }; return }
            guard isShort else { return }
            switch k {
            case .left: run { await model.previous() }
            case .right: run { await model.next() }
            case .up: go(.lists)
            case .down: go(.next)
            case .centre, .playPause: run { await model.toggle() }
            case .back: break
            }
        }
    }
    @State private var asleep: RemoteKeys.Key?
    /// When a touch last ended the resting picture. A thumb often brushes the surface on its way to Back.
    @State private var stirred = Date.distantPast

    /// While the ring is held: slowly at first, then faster. The sound goes on from the new place when it's let go.
    private func wind(_ way: Double) {
        winding = (model.position(), way)
        winder = Task {
            var speed = 12.0
            while !Task.isCancelled, let w = winding {
                try? await Task.sleep(for: .milliseconds(50))
                guard !Task.isCancelled else { return }
                winding = (min(max(0, w.at + way * speed * 0.05), max(0, (model.currentSong?.duration ?? 0) - 1)), way); speed = min(60, speed * 1.02); touched += 1
            }
        }
    }
}

/// The remote's ring, drawn as it lies in the hand.
private struct Ring: View {
    var isPlaying: Bool, lit: RemoteKeys.Key?, ground: Ground
    var body: some View {
        ZStack {
            Circle().strokeBorder(ground.ink.opacity(0.13), lineWidth: 58)
            Circle().fill(ground.ink).frame(width: 94, height: 94).opacity(lit == .centre || lit == .playPause ? 0.7 : 1)
            Image(systemName: isPlaying ? "pause.fill" : "play.fill").font(.system(size: 40)).foregroundStyle(ground.color).offset(x: isPlaying ? 0 : 3)
            sign("backward.fill", .left, -86, 0); sign("forward.fill", .right, 86, 0); sign("chevron.up", .up, 0, -86); sign("chevron.down", .down, 0, 86)
        }
        .foregroundStyle(ground.ink).accessibilityHidden(true)
    }
    private func sign(_ n: String, _ k: RemoteKeys.Key, _ x: Double, _ y: Double) -> some View {
        Image(systemName: n).font(.system(size: 28, weight: .bold)).frame(width: 54, height: 54).background(ground.ink.opacity(lit == k ? 0.25 : 0), in: .circle).offset(x: x, y: y)
    }
}

/// The player for VoiceOver and Switch Control: the same things as buttons that can be focused and spoken.
private struct Controls: View {
    var ground: Ground, go: (Spot) -> Void, menu: () -> Void
    @Environment(AppModel.self) private var model
    var body: some View {
        VStack(alignment: .leading, spacing: 18) {
            HStack(spacing: 18) {
                b("Previous Song", "backward.fill") { run { await model.previous() } }
                b(model.isPlaying ? "Pause" : "Play", model.isPlaying ? "pause.fill" : "play.fill") { run { await model.toggle() } }
                b("Next Song", "forward.fill") { run { await model.next() } }
                b("More", "ellipsis", menu)
            }
            HStack(spacing: 18) { b("What's Next", nil) { go(.next) }; b("Playlists", nil) { go(.lists) } }
        }
        .onPlayPauseCommand { run { await model.toggle() } }
    }
    private func b(_ name: String, _ symbol: String?, _ act: @escaping () -> Void) -> some View {
        Button(action: act) { Group { if let symbol { Image(systemName: symbol).font(.system(size: 40)).frame(width: 100) } else { Text(name).font(.system(size: 32, weight: .semibold)).padding(.horizontal, 30) } }.frame(height: 100) }
            .buttonStyle(OnSleeve(ground: ground)).accessibilityLabel(name)
    }
}
struct OnSleeve: ButtonStyle {
    var ground: Ground
    @Environment(\.isFocused) private var isFocused
    func makeBody(configuration c: Configuration) -> some View { c.label.foregroundStyle(isFocused ? ground.color : ground.ink).background(ground.ink.opacity(isFocused ? 1 : 0.13), in: .rect(cornerRadius: 22)).opacity(c.isPressed ? 0.8 : 1) }
}

/// A long press on the centre: what can be done with the song that plays.
private struct NowMenu: View {
    var song: Song, say: (String) -> Void, close: () -> Void
    @Environment(AppModel.self) private var model
    @State private var picksList = false
    @State private var steers = false
    @FocusState private var first: Bool
    var body: some View {
        ZStack {
            Color.black.opacity(0.42)
            VStack(alignment: .leading, spacing: 4) {
                Text(picksList ? "Add to a playlist" : steers ? "Suggest" : "\(song.title) · \(song.artist ?? "")").font(.system(size: 26, weight: .medium)).lineLimit(1).opacity(0.6).padding(.horizontal, 20).padding(.bottom, 10)
                if picksList {
                    ScrollView { VStack(spacing: 4) { ForEach(model.playlists.filter { !$0.isReadOnly }) { p in item(p.name) { model.add([song], to: p.id); say("Added to \(p.name)"); close() } } } }.frame(maxHeight: 560).fixedSize(horizontal: false, vertical: true)
                } else if steers {
                    steer("This song", model.rating(song), nil) { model.steer([song], $0) }
                    if let a = song.mainArtist { steer(a.name, model.rating(artist: a.id), a.name) { model.steer(artist: a.id, $0) } }
                } else {
                    let isLoved = model.isLoved(song), q = model.queue, mode = model.now.repeat
                    item(isLoved ? "Remove from Favorites" : "Add to Favorites") { model.love([song], !isLoved); say(isLoved ? "Removed from Favorites" : "In Favorites"); close() }.focused($first)
                    item("Add to a Playlist") { picksList = true }
                    item("Suggest More or Less") { steers = true }
                    item(q.isShuffled ? "Back to the Playlist's Order" : "Shuffle the Rest") { run { await model.setShuffled(!q.isShuffled) }; say(q.isShuffled ? "Back in order" : "The rest is shuffled. The queue stays as it is"); close() }
                    item(mode == .off ? "Repeat the Playlist" : mode == .all ? "Repeat This Song" : "Stop Repeating") { run { await model.setRepeat(mode == .off ? .all : mode == .all ? .one : .off) }; say(mode == .off ? "Starts again when it ends" : mode == .all ? "This song again and again" : "Doesn't repeat"); close() }
                }
            }
            .padding(22).frame(width: 780).background(Color.side, in: .rect(cornerRadius: 28)).shadow(color: .black.opacity(0.45), radius: 60, y: 30)
        }
        .focusSection().onAppear { first = true }.onExitCommand(perform: close)
        .onPlayPauseCommand { run { await model.toggle() } }
    }
    @ViewBuilder private func steer(_ name: String, _ stars: Int, _ who: String?, _ act: @escaping (Steer) -> Void) -> some View {
        let s = Steering(stars: stars)
        Text(s.state.map { "\(name): \($0)" } ?? name).font(.system(size: 26, weight: .medium)).lineLimit(1).opacity(0.6).padding(.horizontal, 20).padding(.top, 12)
        ForEach(s.isNever ? [("Suggest Again", Steer.neutral)] : [("More Often", .more), ("Less Often", .less), ("Never", .never)], id: \.0) { n, to in
            item(n) { act(to); say(Steering.said(to, stars, who)); close() }
        }
    }
    private func item(_ name: String, _ act: @escaping () -> Void) -> some View {
        Button(action: act) { Text(name).font(.system(size: 36, weight: .semibold)).lineLimit(1).frame(maxWidth: .infinity, alignment: .leading).padding(20) }.buttonStyle(RowButton(corner: 16))
    }
}

/// After three minutes: the sleeve and the title, dimmed, somewhere else every minute, so that nothing burns in.
private struct Resting: View {
    var song: Song, ground: Ground
    @Environment(AppModel.self) private var model
    @Environment(\.accessibilityReduceMotion) private var isStill
    @State private var spot = CGPoint(x: 1130, y: 130)
    private static let spots = [CGPoint(x: 170, y: 130), CGPoint(x: 1180, y: 200), CGPoint(x: 620, y: 90), CGPoint(x: 1230, y: 150), CGPoint(x: 240, y: 210)]
    var body: some View {
        let g = Ground(r: ground.r, g: ground.g, b: ground.b).fitting(isDark: true)
        ZStack(alignment: .topLeading) {
            g.color; Color.black.opacity(0.45)
            VStack(alignment: .leading, spacing: 8) {
                Cover(album: model.currentAlbum, size: .full).frame(width: 520, height: 520).opacity(0.86).padding(.bottom, 20)
                Text(song.title).headline(66).lineLimit(2).opacity(0.8)
                Text(song.artist ?? "").font(.system(size: 34)).lineLimit(1).opacity(0.5)
            }
            // Moves as one piece, also when the sleeve comes in later.
            .foregroundStyle(.white).frame(width: 520, alignment: .leading).geometryGroup().offset(x: spot.x, y: spot.y)
        }
        // Slowly on its way all the time, or, for somebody who doesn't want movement, only with a new song.
        .task(id: isStill ? song.id : "") {
            var i = Int.random(in: 0..<Self.spots.count)
            if isStill { spot = Self.spots[i]; return }
            while !Task.isCancelled { i = (i + 1) % Self.spots.count; withAnimation(.linear(duration: 40)) { spot = Self.spots[i] }; try? await Task.sleep(for: .seconds(40)) }
        }
    }
}
