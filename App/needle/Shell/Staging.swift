import AppCore
import MockServer
import OpenSubsonic
import SwiftUI

/// Sets the demo up for a screenshot: `-demo YES -open "playlist:Sunday" -do "type:salt;enter;down;next" -theme dark`.
/// Only the demo looks at these, never a real library.
enum Staging {
    private static func value(_ k: String) -> String? { UserDefaults.standard.string(forKey: k) }
    static var isOn: Bool { value("open") != nil || value("do") != nil }

    #if os(iOS)
    /// The iPhone Duo's screens in points, on a simulator that's larger than both: `-duo closed`, `open` or `upright`, and the steps
    /// `unfold` and `fold`. The status bar and the camera stand at the right, as there. There's no simulator of the device for this Xcode.
    static let isDuo = value("duo") != nil
    static func duo(_ how: String, animated: Bool = false) {
        guard let scene = UIApplication.shared.connectedScenes.compactMap({ $0 as? UIWindowScene }).first, let w = scene.windows.first else { return }
        let size = how == "open" ? CGSize(width: 951, height: 669) : how == "upright" ? CGSize(width: 669, height: 951) : CGSize(width: 466, height: 678), all = scene.screen.bounds.size
        scene.windows.forEach { $0.superview?.backgroundColor = .darkGray }
        w.traitOverrides.horizontalSizeClass = how == "closed" ? .compact : .regular
        w.frame = CGRect(x: (all.width - size.width) / 2, y: (all.height - size.height) / 2, width: size.width, height: size.height)
        w.layer.cornerRadius = 38; w.layer.cornerCurve = .continuous; w.clipsToBounds = true
        w.rootViewController?.additionalSafeAreaInsets = how == "upright" ? UIEdgeInsets(top: 82, left: 0, bottom: 34, right: 0) : UIEdgeInsets(top: 0, left: 0, bottom: 34, right: 84)
    }
    #endif

    private static func share(_ m: AppModel, _ mock: MockNavidrome) async {
        mock.setSharing(with: ["Ben", "Anna"])
        let all = m.catalogue.albums.flatMap { a in a.songs.enumerated().filter { $0.offset % 4 == 2 }.map(\.element.id) }
        let id = mock.share("Kitchen, Loud", from: "Ben", songs: Array(all.prefix(9)))
        mock.add(Array(all.dropFirst(9).prefix(2)), to: id, as: "Ben")
        mock.share("Night Shift", from: "Anna", role: "listen", songs: Array(all.dropFirst(12).prefix(14)))
        await m.refresh(force: true)
    }

    static func prepare(_ m: AppModel, _ place: Place, _ mock: MockNavidrome) async {
        #if os(iOS)
        if let d = value("duo") { duo(d) }
        #endif
        guard isOn else { return }
        m.change { $0.loadsRecent = false }
        if value("model") == "off" { mock.setModel(false); await m.composer.look() }
        func song(_ t: String, _ artist: String? = nil) -> Song? { m.catalogue.songs(matching: t).first { $0.title == t && (artist == nil || $0.artist == artist) } }
        if value("situation") != "first" {
            let sunday = [("Dimanche", nil), ("Glasshouse Weather", "Odile Marrow"), ("The Milking Bell", nil), ("Sem pressa", nil), ("Blue Hour", nil), ("Low Sun", nil), ("the slow one", nil)].compactMap { song($0.0, $0.1) }
            let adagio = m.catalogue.songs(matching: "Mudflats").prefix(1)
            fill(m, "Sunday Morning, Slowly", Array(sunday.prefix(6)) + adagio + sunday.suffix(1))
            let coast = m.catalogue.albums.flatMap { a in a.songs.enumerated().filter { $0.offset % 5 == 1 }.map(\.element) }
            let drive = fill(m, "Drive to the Coast", coast)
            for n in ["Winter timetable", "Night Ferry", "Hedgerow", "Paper Boats"] { if let a = m.catalogue.albums.first(where: { $0.name.lowercased().hasPrefix(n.lowercased()) }) { await m.play(a) } }
            if value("situation") == "many" {
                for (i, n) in ["Slow Dinner", "Kitchen, Loud", "Night Shift", "Running, Badly", "Rain on the Roof", "First Warm Day", "Long Way Home"].enumerated() {
                    let p = m.makePlaylist(n, coast.indices.filter { $0 % 7 == i }.map { coast[$0] })
                    if i < 3 { await m.play(QueueSource(.playlist, id: p.id, title: n), m.songs(p)) }
                }
            }
            if let p = m.playlists.first(where: { $0.name.hasPrefix("Sunday") }) { await m.play(QueueSource(.playlist, id: p.id, title: p.name), m.songs(p)) }
            await m.play(QueueSource(.playlist, id: drive.id, title: drive.name), coast, at: coast.firstIndex { $0.title == "Salt Year" } ?? 6)
            await wait { m.now.phase == .playing }
            await m.pause(); await m.seek(to: 72)
            await m.addToQueue(["赤いポスト", "Canal Lights", "Voicemail From a Tunnel"].compactMap { song($0) })
        }
        // Ben shares one and has added to it since, Anna has one of ours and added two songs. The TV stages the same.
        if value("situation") == "shared" {
            await Self.share(m, mock)
            if let p = m.playlists.first(where: { $0.name.hasPrefix("Sunday") }) { await m.share(p, with: m.people.first { $0.name == "Anna" } ?? .init(user: "anna", name: "Anna"), role: .add); mock.add(["Canal Lights", "Brine"].compactMap { song($0)?.id }, to: p.id, as: "Anna"); await m.refresh(force: true) }
        }
        // `-elsewhere "Living Room"`: an Apple TV that plays. The step `control` takes it over.
        if let name = value("elsewhere"), let p = m.playlists.first(where: { $0.name.hasPrefix("Sunday") }) {
            mock.addDevice(name: name, source: ("playlist", p.id, p.name), songs: m.songs(p).map { ($0.id, $0.title, $0.artist ?? "") }, at: 41)
            await wait { !m.devices.isEmpty }
        }
        if value("situation") == "downloads" {
            for p in m.playlists where p.name.hasPrefix("Sunday") { await m.keep(QueueSource(.playlist, id: p.id, title: p.name)) }
            for a in m.catalogue.albums.prefix(1) { await m.keep(QueueSource(.album, id: a.id, title: a.name)) }
            await m.keep(["Fog Signal", "Brine"].compactMap { t in m.catalogue.albums.lazy.flatMap(\.songs).first { $0.title == t } })
            await wait(20) { m.keptSongs.allSatisfy { m.here[$0] != nil } }
        }
        // Everything asked for on a network that costs money.
        if value("situation") == "waiting" { m.network.set(kind: .metered); for p in m.playlists where p.name.hasPrefix("Sunday") { await m.keep(QueueSource(.playlist, id: p.id, title: p.name)) } }
        if value("situation") == "empty" { for p in m.playlists { await m.deletePlaylist(p.id) } }
        if value("situation") == "offline" { mock.setReachable(false); await m.refresh(force: true) }
        place.isAway = false
        if let o = value("open") {
            let kind = String(o.prefix { $0 != ":" }), name = String(o.drop { $0 != ":" }.dropFirst())
            switch kind {
            case "playlist": if let p = m.playlists.first(where: { $0.name.hasPrefix(name) }) { place.begin(.playlist(p.id)) }
            case "share": if let p = m.playlists.first(where: { $0.name.hasPrefix(name) }) ?? m.theirs.first(where: { $0.name.hasPrefix(name) }) { place.begin(.playlist(p.id)); place.sharing = .share(p.id) }
            case "leave": if let p = m.theirs.first(where: { $0.name.hasPrefix(name) }) { place.begin(.playlist(p.id)); place.sharing = .leave(p.id) }
            case "given": if let p = m.theirs.first(where: { $0.name.hasPrefix(name) }) { place.begin(.playlist(p.id)) }
            case "album": if let a = m.catalogue.albums.first(where: { $0.name.hasPrefix(name) }) { place.open(.album(a.id)) }
            case "artist": if let a = m.catalogue.artists.first(where: { $0.name == name }) { place.open(.artist(a.id)) }
            case "queue": place.begin(.upNext)
            case "library": place.begin(.home); place.tab = .library
            case "settings": place.showsSettings = true
            case "songs": place.begin(.songs)
            case "albums": place.begin(.albums)
            case "artists": place.begin(.artists)
            case "downloaded": place.begin(.downloaded)
            case "new": place.newPlaylist()
            case "describe": place.describe()
            case "player": place.showsPlayer = true
            case "home": place.begin(.home)
            case "favorites": place.begin(.favorites)
            case "playlists": place.begin(.playlists)
            default: place.begin(.search)
            }
        }
        // The touch tests wait for this.
        CFNotificationCenterPostNotification(CFNotificationCenterGetDarwinNotifyCenter(), CFNotificationName("de.specht-labs.needle.staged" as CFString), nil, nil, true)
        for step in value("do")?.split(separator: ";") ?? [] {
            try? await Task.sleep(for: .milliseconds(400))
            let (what, with) = (step.prefix { $0 != ":" }, String(step.drop { $0 != ":" }.dropFirst()))
            switch what {
            case "type": place.text = with
            case "enter": place.enter()
            case "next": place.enter(.next)
            case "queue": place.enter(.queue)
            case "play": place.enter(.play)
            case "down": place.move(1)
            case "player": place.showsPlayer = true
            case "typing": place.isTyping = true
            case "song": if let s = song(with) { await m.play(m.catalogue.album(ofSong: s.id)!, from: s); await m.pause() }
            case "control": if let d = m.devices.first { await m.control(d); await wait { m.isFarKnown } }
            case "undo": place.undo()
            case "away": await m.pause(); place.putAway()
            case "steer": if let s = m.pickedSongs.first { m.steer([s], .never); place.say(Steering.said(.never, 0)) }
            #if os(macOS)
            case "keys": for c in with { press(String(c), 0) ; try? await Task.sleep(for: .milliseconds(30)) }
            // As it is on the keyboard, "key:36+cmd".
            case "key": let p = with.split(separator: "+"); press(p[0] == "49" ? " " : p[0] == "38" ? "j" : p[0] == "6" ? "z" : p[0] == "3" ? "f" : p[0] == "37" ? "l" : "\r", UInt16(p[0]) ?? 0, p.dropFirst().reduce([]) { $0.union($1 == "cmd" ? .command : $1 == "shift" ? .shift : .option) })
            case "print": print("STATE page=\(place.page) text=\(place.text) selected=\(place.rows.first { $0.id == place.selected }?.song.title ?? "-") rows=\(place.rows.count) message=\(place.message?.text ?? "-") songs=\(place.playlist?.songIDs.count ?? -1) queue=\(m.queue.added.compactMap { m.catalogue.song($0.songID)?.title }) phase=\(m.now.phase) now=\(m.currentSong?.title ?? "-") preview=\(m.preview?.song.title ?? "-")"); fflush(stdout)
            #endif
            case "focus": place.focus()
            case "wait": try? await Task.sleep(for: .seconds(Double(with) ?? 1))
            #if os(iOS)
            case "unfold": duo("open")
            case "fold": duo("closed")
            case "upright": duo("upright")
            #endif
            #if os(macOS)
            case "wide": NSApp.windows.first(where: \.isVisible)?.setContentSize(NSSize(width: 1360, height: 860))
            case "narrow": NSApp.windows.first(where: \.isVisible)?.setContentSize(NSSize(width: 780, height: 700))
            #endif
            case "suggest": await answer(m, mock, with); place.suggest()
            case "listen": if let s = place.rows.first(where: { $0.id == place.selected })?.song { place.listen(s) }
            case "name": place.name(with)
            case "wish": m.composer.wish = with
            case "compose": m.composer.wish = with; place.compose()
            case "again": if let d = m.composer.drafts.first { m.composer.goOn(d.id) }
            case "break": mock.breakModel(after: Int(with) ?? 8)
            case "change": if let d = m.composer.drafts.first { m.composer.type(with, in: d.id) }
            case "slow": mock.setModel(true, wait: 8, pause: 0.1); await m.composer.look()
            case "long": mock.setModel(true, wait: 0.5, pause: 0.5); await m.composer.look()
            case "second": place.describe(); m.composer.wish = "Another one, for the evening"; place.compose()
            case "field": place.describe()
            case "home": place.open(.home)
            case "go": if place.isPhone { place.tab = .library } else { place.open(.songs) }
            case "lists": if place.isPhone { place.tab = .playlists } else { place.open(.playlists) }
            case "send": if let d = m.composer.drafts.first { m.composer.change(d.id, d.typed) }
            case "draft": if let d = m.composer.drafts.first { place.open(.draft(d.id)) }
            case "trouble": mock.setModelTrouble(with.isEmpty ? nil : with)
            case "written": await wait(20) { !m.composer.isBusy }
            case "save": place.saveDraft()
            case "escape": _ = place.escape()
            default: break
            }
        }
    }

    #if os(macOS)
    /// A key as if somebody pressed it, by way of the app's own event queue. No other app sees it.
    private static func press(_ c: String, _ code: UInt16, _ flags: NSEvent.ModifierFlags = []) {
        guard let w = NSApp.windows.first(where: \.isVisible) else { return }
        for t in [NSEvent.EventType.keyDown, .keyUp] {
            if let e = NSEvent.keyEvent(with: t, location: .zero, modifierFlags: flags, timestamp: ProcessInfo.processInfo.systemUptime, windowNumber: w.windowNumber, context: nil, characters: c, charactersIgnoringModifiers: c, isARepeat: false, keyCode: code) { NSApp.postEvent(e, atStart: false) }
        }
    }
    #endif

    /// The demo's server has some playlists already.
    @discardableResult private static func fill(_ m: AppModel, _ name: String, _ songs: [Song]) -> SavedPlaylist {
        guard let p = m.playlists.first(where: { $0.name == name && !$0.isReadOnly }) else { return m.makePlaylist(name, songs) }
        m.changePlaylist(p.id, nil) { $0.songIDs = songs.map(\.id) }
        return m.playlists.first { $0.id == p.id } ?? p
    }

    /// Prepared suggestions, so that a picture shows reasons that make sense.
    private static func answer(_ m: AppModel, _ mock: MockNavidrome, _ how: String) async {
        mock.setModel(how != "off", wait: how == "wait" ? 60 : 0.2); await m.composer.look()
        if how == "fail" { mock.setModelTrouble("failed") }
        mock.setPicks([("Kettle", "as quiet as Glasshouse Weather, from her next album"), ("La buée", "the song after Dimanche"), ("Janela azul", "guitar and voice, like Sem pressa"), ("Cow Parsley", "unaccompanied, no drums"), ("Balance Brought Forward", "the slow end of the Blue Hour session"), ("Stearin", "solo piano"), ("Early Potatoes", "home recording, like the slow one")])
    }

    private static func wait(_ seconds: Double = 8, _ what: () -> Bool) async {
        let end = ContinuousClock.now + .seconds(seconds)
        while !what(), ContinuousClock.now < end { try? await Task.sleep(for: .milliseconds(30)) }
    }

    /// Appearance and text size by argument, so that screenshots don't touch the system's settings.
    struct Look: ViewModifier {
        func body(content: Content) -> some View {
            let theme: ColorScheme? = switch Staging.value("theme") { case "dark": .dark; case "light": .light; default: nil }
            if Staging.value("text") == "large" { content.preferredColorScheme(theme).dynamicTypeSize(.accessibility2) } else { content.preferredColorScheme(theme) }
        }
    }
}
