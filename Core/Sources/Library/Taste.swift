import Foundation
import OpenSubsonic

/// What somebody likes, worked out from what's on this device, and what they might want to hear next. No model, no service: it
/// adds up what was played, loved, rated and put into playlists, and compares every song with that. `docs/understanding/picks.md` explains it.
public struct Taste: Sendable {
    /// Everything it looks at. A value, so the work can be done beside the main thread.
    public struct Evidence: Sendable {
        public var catalogue: Catalogue, history: History, playlists: [[String]], loved: Set<String>, ratings: [String: Int], now: Date
        /// `ratings` has every one there is. Otherwise only those the catalogue doesn't know yet.
        public var knowsRatings = false
        /// For some of `seeds`, the songs that sound like it, the closest first. A server that analyses the music knows that.
        public var sounds: [String: [String]] = [:]
        public init(catalogue: Catalogue, history: History, playlists: [[String]], loved: Set<String>, ratings: [String: Int] = [:], knowsRatings: Bool = false, now: Date = .now) {
            self.catalogue = catalogue; self.history = history; self.playlists = playlists; self.loved = loved; self.ratings = ratings; self.knowsRatings = knowsRatings; self.now = now
        }
        func rating(_ s: Song) -> Int { ratings[s.id] ?? (knowsRatings ? 0 : s.userRating ?? 0) }
    }
    /// Why something was picked, for a line under it.
    public enum Reason: Sendable, Hashable, Codable {
        /// More of an artist that's played a lot.
        case artist(String)
        case genre(String)
        /// Sounds like a song that's liked, by its title.
        case sound(String)
        /// Stands in playlists beside music that's liked.
        case company
        /// Liked, and not heard for a while.
        case again
        /// New in the library and close to what's liked.
        case fresh
        /// Outside of the usual, on purpose.
        case detour
    }
    public struct Pick: Sendable, Hashable, Identifiable, Codable {
        public var id: String, reason: Reason
        public init(id: String, reason: Reason) { self.id = id; self.reason = reason }
    }
    public struct Picks: Sendable, Equatable, Codable {
        /// Songs in the order they're meant to be heard, by song id.
        public var songs: [Pick] = []
        /// Albums of which at most a quarter was ever played, by album id.
        public var albums: [Pick] = []
        public init() {}
    }

    /// Half of what a play counts is gone after this many days.
    static let fading = 45.0
    /// How long a song rests until it's as welcome as before, in days.
    static let rest = 21.0
    /// How many songs a server is asked about.
    static let seedCount = 12
    /// What's left of the chances of a song, or of everything by an artist, after "Suggest Less".
    static let less = 0.35

    private struct Traits { var artists: [String], genres: [String], decade: Int?, moods: [String], tempo: Int? }

    private let evidence: Evidence
    private var artists: [String: Double] = [:], genres: [String: Double] = [:], decades: [Int: Double] = [:], company: [String: Double] = [:]
    private var moods: [String: Double] = [:], tempos: [Int: Double] = [:]
    /// How much a song sounds like one that's liked, from 0 to 1, and which one that is.
    private var sounds: [String: (much: Double, like: String)] = [:]
    /// The songs liked most, to ask a server what sounds like them. At most two by an artist.
    public private(set) var seeds: [String] = []
    private var last: [String: Date] = [:], plays: [String: Int] = [:]
    /// Songs with plays nobody knows the time of.
    private var before = Set<String>()
    /// Something is known. Without that, everything is as good as anything else.
    public private(set) var isInformed = false

    public init(_ e: Evidence) {
        evidence = e
        let c = e.catalogue
        // How much each song speaks for itself.
        var weight: [String: Double] = [:]
        // What comes after the moment this is made for doesn't count yet, so that every device finds the same.
        for p in e.history.plays where p.at <= e.now {
            weight[p.songID, default: 0] += (p.isWhole ? 1 : 0.6) * pow(0.5, max(0, e.now.timeIntervalSince(p.at)) / 86400 / Self.fading)
            last[p.songID] = max(last[p.songID] ?? .distantPast, p.at); plays[p.songID, default: 0] += 1
        }
        for p in e.history.skips where p.at <= e.now { weight[p.songID, default: 0] -= 0.4 * pow(0.5, max(0, e.now.timeIntervalSince(p.at)) / 86400 / Self.fading) }
        for id in e.playlists.joined() { weight[id, default: 0] += 0.7 }
        for id in e.loved { weight[id, default: 0] += 2.5 }

        let own = e.history.shared(until: c.fetched)
        var often: (artist: [String: Int], genre: [String: Int], decade: [Int: Int]) = ([:], [:], [:])
        var mood: [String: Int] = [:], tempo: [Int: Int] = [:], liked: [(id: String, who: String, w: Double)] = []
        for a in c.albums {
            for s in a.songs {
                // Plays from other apps are only a number without a date, so they count less, and less the more there are. Our own are
                // in that number as well, and were counted above.
                var w = weight[s.id] ?? 0
                let n = (s.playCount ?? 0) - own[s.id, default: 0]
                if n > 0 { w += 0.35 * log2(1 + Double(n)); before.insert(s.id) }
                switch e.rating(s) { case 5: w += 1.5; case 4: w += 0.8; case 2: w -= 0.8; case 1: w -= 1.5; default: break }
                let t = Self.traits(s, a)
                if w > 0, e.rating(s) != 1 { liked.append((s.id, t.artists.first ?? "", Self.round(w))) }
                for x in t.moods { mood[x, default: 0] += 1; if w != 0 { moods[x, default: 0] += w / Double(t.moods.count) } }
                if let x = t.tempo { tempo[x, default: 0] += 1; if w != 0 { tempos[x, default: 0] += w } }
                for x in t.artists { often.artist[x, default: 0] += 1; if w != 0 { artists[x, default: 0] += w } }
                for x in t.genres { often.genre[x, default: 0] += 1; if w != 0 { genres[x, default: 0] += w / Double(t.genres.count) } }
                if let d = t.decade { often.decade[d, default: 0] += 1; if w != 0 { decades[d, default: 0] += w } }
            }
        }
        isInformed = artists.values.contains { $0 > 0 }
        // Fifty plays spread over a huge genre say less than over a small one. The root keeps one lucky song from winning.
        artists = Self.level(artists) { Double(often.artist[$0] ?? 1) }
        genres = Self.level(genres) { Double(often.genre[$0] ?? 1) }
        decades = Self.level(decades) { Double(often.decade[$0] ?? 1) }
        moods = Self.level(moods) { Double(mood[$0] ?? 1) }
        // 118 and 122 are the same to anybody listening, so what's next to it counts half.
        let near = Dictionary(uniqueKeysWithValues: tempo.keys.map { t in (t, (tempos[t] ?? 0) + 0.5 * ((tempos[t - 1] ?? 0) + (tempos[t + 1] ?? 0))) })
        tempos = Self.level(near) { t in Double(tempo[t] ?? 1) + 0.5 * Double((tempo[t - 1] ?? 0) + (tempo[t + 1] ?? 0)) }

        var by: [String: Int] = [:]
        for x in liked.sorted(by: { ($0.w, $0.id) > ($1.w, $1.id) }) where seeds.count < Self.seedCount && by[x.who, default: 0] < 2 && e.ratings[x.who] != 1 {
            by[x.who, default: 0] += 1; seeds.append(x.id)
        }
        // The first in a list counts fully, the last one half. Only the order is used: how servers count closeness differs.
        for id in seeds {
            guard let like = e.sounds[id], let title = c.song(id)?.title else { continue }
            for (i, x) in like.enumerated() where x != id {
                let much = 1 - 0.5 * Double(i) / Double(like.count)
                if much > sounds[x]?.much ?? 0 { sounds[x] = (much, title) }
            }
        }

        // Somebody said so themselves. That weighs more than what they happened to play.
        for a in often.artist.keys { switch e.ratings[a] { case 5: artists[a] = min(1, (artists[a] ?? 0) + 0.6); case 4: artists[a] = min(1, (artists[a] ?? 0) + 0.3); case 2: artists[a] = max(-1, (artists[a] ?? 0) - 0.3); default: break } }
        isInformed = isInformed || artists.values.contains { $0 > 0 }

        // Who shares playlists with artists that are liked.
        var seats: [String: (sum: Double, n: Double)] = [:]
        for list in e.playlists where list.count > 1 {
            let here = Set(list.compactMap { id in c.song(id).flatMap { s in Self.traits(s, c.album(ofSong: id)).artists.first } })
            guard here.count > 1 else { continue }
            let all = here.reduce(0) { $0 + max(0, artists[$1] ?? 0) }
            for a in here { let v = seats[a] ?? (0, 0); seats[a] = (v.sum + (all - max(0, artists[a] ?? 0)) / Double(here.count - 1), v.n + 1) }
        }
        company = Self.level(seats.mapValues { $0.sum / $0.n }) { _ in 1 }
    }

    // MARK: Comparing

    private static func traits(_ s: Song, _ a: Album?) -> Traits {
        var who = (s.artists.isEmpty ? a?.artists ?? [] : s.artists).map { $0.id.isEmpty ? $0.name : $0.id }
        if who.isEmpty { who = [s.artistID ?? s.artist ?? a?.artistID ?? a?.artist].compactMap(\.self) }
        let year = a?.originalReleaseDate?.year ?? s.year ?? a?.year
        return Traits(artists: who, genres: s.genres.isEmpty ? a?.genres ?? [] : s.genres, decade: year.map { $0 / 10 }, moods: Array(Set(s.moods.map { $0.lowercased() })).sorted(), tempo: s.bpm.flatMap(Self.tempo))
    }

    /// In steps of ten. 70 and 140 are often the same song counted differently, so everything is brought between 80 and 160.
    private static func tempo(_ bpm: Int) -> Int? {
        guard (30...300).contains(bpm) else { return nil }
        var b = bpm
        while b < 80 { b *= 2 }; while b >= 160 { b /= 2 }
        return b / 10
    }

    /// Brings weights to at most 1, so that artists, genres and decades can be added up.
    private static func level<K: Hashable>(_ w: [K: Double], _ size: (K) -> Double) -> [K: Double] {
        let v = Dictionary(uniqueKeysWithValues: w.map { ($0.key, $0.value / size($0.key).squareRoot()) })
        guard let top = v.values.max(), top > 0 else { return v.mapValues { max(-1, $0) } }
        return v.mapValues { max(-1, $0 / top) }
    }

    /// How well a song fits, from about -1 to 1, and what speaks for it most.
    func fit(_ s: Song, _ a: Album?) -> (score: Double, reason: Reason) {
        let t = Self.traits(s, a)
        let who = t.artists.map { artists[$0] ?? 0 }.max() ?? 0, beside = t.artists.map { company[$0] ?? 0 }.max() ?? 0
        let kind = t.genres.map { (name: $0, w: genres[$0] ?? 0) }.max { $0.w < $1.w }, era = t.decade.flatMap { decades[$0] } ?? 0
        let heard = sounds[s.id]
        let parts: [(Double, Reason)] = [(0.42 * who, .artist(s.artist ?? a?.artist ?? "")), (0.33 * (kind?.w ?? 0), .genre(kind?.name ?? "")), (0.15 * beside, .company), (0.25 * (heard?.much ?? 0), .sound(heard?.like ?? ""))]
        let best = parts.max { $0.0 < $1.0 }!
        // Mood and tempo take their share from the rest. A song without those tags is judged by the rest alone, and has no disadvantage.
        var rest = parts.prefix(3).reduce(0) { $0 + $1.0 } + 0.1 * era, feel = 0.0
        if !t.moods.isEmpty { feel += 0.12 * t.moods.reduce(0) { $0 + (moods[$1] ?? 0) } / Double(t.moods.count); rest *= 0.88 }
        if let x = t.tempo { feel += 0.06 * (tempos[x] ?? 0); rest *= 0.94 }
        return (Self.round(rest + feel + parts[3].0), best.0 > 0 ? best.1 : .detour)
    }

    /// 0 for "Never Suggest", less than 1 for "Suggest Less". The song and everybody who plays on it count.
    private func welcome(_ s: Song, _ a: Album?) -> Double {
        let r = [evidence.rating(s)] + Self.traits(s, a).artists.map { evidence.ratings[$0] ?? 0 }
        return r.contains(1) ? 0 : r.reduce(1) { $1 == 2 ? $0 * Self.less : $0 }
    }

    /// 0 right after a play, near 1 once it has rested. Something never heard is a little more than that.
    private func appetite(_ id: String) -> Double {
        guard let d = last[id] else { return 1.15 }
        return 1 - pow(0.5, max(0, evidence.now.timeIntervalSince(d)) / 86400 / Self.rest)
    }

    // MARK: Picking

    /// The same all day, another choice tomorrow.
    public func picks(songs count: Int = 25, albums albumCount: Int = 12) -> Picks {
        let c = evidence.catalogue, day = Int(evidence.now.timeIntervalSince1970 / 86400)
        var out = Picks(), pool: [(song: Song, album: Album, score: Double, reason: Reason)] = [], shelf: [(album: Album, score: Double, reason: Reason)] = []
        for a in c.albums where (a.created ?? .distantPast) <= evidence.now {
            var sum = 0.0, chances = 0.0, best: (score: Double, reason: Reason)?, heard = 0
            // Three months after it came into the library an album isn't news any more.
            let age = a.created.map { evidence.now.timeIntervalSince($0) / 86400 } ?? .infinity, news = max(0, 1 - max(0, age) / 90)
            for s in a.songs {
                let f = fit(s, a), wish = appetite(s.id)
                sum += f.score; if f.score > best?.score ?? -.infinity { best = f }
                if last[s.id] != nil || before.contains(s.id) { heard += 1 }
                let open = welcome(s, a); chances += open
                guard open > 0 else { continue }
                let known = plays[s.id, default: 0] > 0 || evidence.loved.contains(s.id)
                let luck = Self.chance(s.id, day)
                let value = f.score + 0.12 * news + 0.25
                pool.append((s, a, (value > 0 ? value * open : value) * wish * (0.75 + 0.5 * luck), known && f.score > 0 ? .again : news > 0.3 && f.score > 0.1 ? .fresh : f.reason))
            }
            if heard * 4 <= a.songs.count, chances > 0, let best { shelf.append((a, sum / Double(a.songs.count) + 0.3 * news + 0.15 * Self.chance(a.id, day) - 0.5 * (1 - chances / Double(a.songs.count)), news > 0.3 ? .fresh : best.reason)) }
        }

        // Interludes and hour-long mixes don't belong between songs, unless there's hardly anything else.
        let proper = pool.filter { $0.song.duration.map { (75...1200).contains($0) } ?? true }
        if proper.count >= count { pool = proper }

        // Songs, best first, but never many from one place: two by an artist, one from an album. If the library is too small for that, the rule loosens.
        pool.sort { ($0.score, $0.song.id) > ($1.score, $1.song.id) }
        var taken = Set<String>(), picked: [Pick] = []
        let detours = isInformed ? count / 6 : 0
        for loose in 1...4 where picked.count < count - detours {
            var byArtist: [String: Int] = [:], byAlbum: [String: Int] = [:]
            for p in picked { if let s = c.song(p.id), let a = c.album(ofSong: p.id) { byArtist[Self.who(s, a), default: 0] += 1; byAlbum[a.id, default: 0] += 1 } }
            for x in pool where picked.count < count - detours && !taken.contains(x.song.id) {
                let who = Self.who(x.song, x.album)
                guard byArtist[who, default: 0] < (evidence.ratings[who] == 2 ? 1 : 2 * loose), byAlbum[x.album.id, default: 0] < loose else { continue }
                byArtist[who, default: 0] += 1; byAlbum[x.album.id, default: 0] += 1
                taken.insert(x.song.id); picked.append(Pick(id: x.song.id, reason: isInformed ? x.reason : .detour))
            }
        }
        // A few from elsewhere: never heard, by artists that don't score. Otherwise taste only ever confirms itself.
        let heard = Set(picked.compactMap { c.song($0.id).flatMap { s in c.album(ofSong: s.id).map { Self.who(s, $0) } } })
        // One that sounds like something liked is a better guess than any other.
        func odds(_ id: String) -> Double { Self.chance(id, day &+ 7) + 0.5 * (sounds[id]?.much ?? 0) }
        var others = Set<String>()
        for x in pool.filter({ last[$0.song.id] == nil && !taken.contains($0.song.id) && fit($0.song, $0.album).score > -0.2 && welcome($0.song, $0.album) == 1 }).sorted(by: { odds($0.song.id) > odds($1.song.id) }) {
            guard others.count < detours else { break }
            let who = Self.who(x.song, x.album)
            if !heard.contains(who), others.insert(who).inserted { taken.insert(x.song.id); picked.insert(Pick(id: x.song.id, reason: .detour), at: min(picked.count, others.count * 6 - 1)) }
        }
        out.songs = Self.spread(picked) { id in c.song(id).flatMap { s in c.album(ofSong: id).map { Self.who(s, $0) } } ?? "" }

        shelf.sort { ($0.score, $0.album.id) > ($1.score, $1.album.id) }
        var seen: [String: Int] = [:]
        for limit in [1, 3, Int.max] {
            for x in shelf where out.albums.count < albumCount && !out.albums.contains(where: { $0.id == x.album.id }) {
                let who = x.album.artistID ?? x.album.artist ?? ""
                if seen[who, default: 0] < limit { seen[who, default: 0] += 1; out.albums.append(Pick(id: x.album.id, reason: isInformed ? x.reason : .fresh)) }
            }
        }
        return out
    }

    private static func who(_ s: Song, _ a: Album) -> String { traits(s, a).artists.first ?? "" }

    /// The same artist not again within four songs, where that's possible.
    private static func spread(_ p: [Pick], _ who: (String) -> String) -> [Pick] {
        var left = p, out: [Pick] = []
        while !left.isEmpty {
            let before = out.suffix(3).map { who($0.id) }
            out.append(left.remove(at: left.firstIndex { !before.contains(who($0.id)) } ?? left.firstIndex { who($0.id) != before.last } ?? 0))
        }
        return out
    }

    /// Sums over sets come in another order on each device, and the last digits with them. They mustn't decide anything.
    private static func round(_ d: Double) -> Double { (d * 1e9).rounded() / 1e9 }

    /// Between 0 and 1, always the same for the same song on the same day. Swift's own hashes change with every start.
    static func chance(_ id: String, _ day: Int) -> Double {
        var h: UInt64 = 0xcbf2_9ce4_8422_2325
        for b in id.utf8 { h = (h ^ UInt64(b)) &* 0x100_0000_01b3 }
        h ^= UInt64(bitPattern: Int64(day)) &* 0x9E37_79B9_7F4A_7C15
        h = (h ^ (h >> 30)) &* 0xBF58_476D_1CE4_E5B9; h = (h ^ (h >> 27)) &* 0x94D0_49BB_1331_11EB; h ^= h >> 31
        return Double(h >> 11) / Double(1 << 53)
    }
}
