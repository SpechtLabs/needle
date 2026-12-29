import Foundation

// Where the mock departs from a real server: songs the catalogue marks as MP3 are AAC in ADTS frames, because nothing
// on these systems can write MP3. They say so (`aac`, `audio/aac`), and asking for an MP3 transcode gives the same.
// Every lossy stream is 48 kHz.
extension MockNavidrome {
    func media(_ r: Request, knobs: State) async -> HTTPResponse {
        guard let id = r.value("id"), let song = library.song(id) else { return Self.failure(70, "data not found", r) }
        let spec = song.audio
        let original = Int(Double(spec.declaredSize) * 8 / spec.duration / 1000)
        let format = r.value("format") ?? ""
        let maxBitRate = r.value("maxBitRate").flatMap(Int.init) ?? 0
        let lower = maxBitRate > 0 && maxBitRate < original
        let asIs = r.endpoint == "download" || !knobs.transcoding || format == "raw"
            || (!lower && (format.isEmpty || format == spec.format.rawValue))
        if asIs {
            var response = await file(AudioStore.Key(spec: spec), type: spec.format.contentType, request: r)
            response.ranges = knobs.ranges
            response.headers["X-Content-Duration"] = String(format: "%g", song.duration)
            if !knobs.ranges { response.headers["Accept-Ranges"] = "none" }
            if r.endpoint == "download" {
                let name = "\(song.title).\(spec.format.rawValue)".addingPercentEncoding(withAllowedCharacters: .alphanumerics) ?? "song"
                response.headers["Content-Disposition"] = "attachment; filename*=UTF-8''\(name)"
            }
            return response
        }
        let target: AudioSpec.Format = format == "mp3" || format == "aac" ? .aac : .opus
        let bitRate = min(maxBitRate > 0 ? maxBitRate : 128, 320)
        return await transcoded(song, to: target, bitRate: bitRate, offset: r.value("timeOffset").flatMap(Int.init) ?? 0, request: r)
    }

    private func transcoded(_ song: MockSong, to format: AudioSpec.Format, bitRate: Int, offset: Int, request: Request) async -> HTTPResponse {
        let offset = min(max(offset, 0), Int(song.duration))
        let key = AudioStore.Key(spec: song.audio, transcode: format, offset: offset, bitRate: max(bitRate, 32) * 1000)
        var response = await file(key, type: format.contentType, request: request)
        // Made while it is sent, so a real server knows neither its length nor how to serve a part of it.
        response.ranges = false
        response.unknownLength = true
        response.headers["Accept-Ranges"] = "none"
        response.headers["X-Content-Type-Options"] = "nosniff"
        response.headers["X-Content-Duration"] = String(format: "%g", song.duration - Double(offset))
        return response
    }

    private func file(_ key: AudioStore.Key, type: String, request: Request) async -> HTTPResponse {
        do { return HTTPResponse(type: type, body: try await audio.data(key)) } catch { return Self.failure(0, "Internal Server Error", request) }
    }

    func coverArt(_ r: Request) -> HTTPResponse {
        let id = r.value("id") ?? ""
        let kind = id.prefix(3), rest = String(id.dropFirst(3))
        let cover: CatalogueFile.Cover?
        if kind == "al-", let album = library.album(rest) {
            cover = album.source.cover
            if cover != nil, let d = Covers.jpeg(artist: album.source.artist, title: album.source.title, size: r.value("size").flatMap(Int.init) ?? 600) { return HTTPResponse(type: "image/jpeg", body: d) }
        } else if kind == "ar-", let artist = library.artist(rest) {
            cover = artist.albumIDs.compactMap(library.album).compactMap(\.source.cover).first
        } else if kind == "pl-", let playlist = state.with({ $0.writes.playlists.first { $0.id == rest } }) {
            cover = playlist.songIDs.compactMap(library.song).compactMap { library.album($0.albumID)?.source.cover }.first
        } else {
            return Self.failure(70, "Artwork not found", r)
        }
        // A known album without art gets Navidrome's placeholder, not an error.
        var response = HTTPResponse(type: "image/png", body: Covers.png(cover, size: r.value("size").flatMap(Int.init) ?? 600))
        response.ranges = false
        return response
    }

    func transcodeDecision(_ r: Request, body: Data, knobs: State) -> HTTPResponse {
        guard r.method == "POST" else {
            var response = HTTPResponse(status: 405, type: "text/plain", body: Data("Method Not Allowed\n".utf8))
            response.headers["Allow"] = "POST"
            return response
        }
        guard let id = r.value("mediaId"), r.value("mediaType") != nil else { return Self.failure(10, "missing required parameter", r) }
        guard let song = library.song(id) else { return Self.failure(70, "media file not found", r) }
        guard let info = (try? JSONSerialization.jsonObject(with: body)) as? [String: Any] else { return Self.failure(0, "invalid JSON request body", r) }
        let spec = song.audio, codec = spec.format.rawValue
        let bitrate = Int(Double(spec.declaredSize) * 8 / song.duration)
        let limit = info["maxAudioBitrate"] as? Int ?? 0
        let direct = (info["directPlayProfiles"] as? [[String: Any]] ?? []).contains { p in
            let containers = p["containers"] as? [String] ?? [], codecs = p["audioCodecs"] as? [String] ?? []
            let container = spec.format == .opus ? "ogg" : codec
            return (containers.isEmpty || containers.contains(container)) && (codecs.isEmpty || codecs.contains(codec))
        } && (limit == 0 || bitrate <= limit)
        // Navidrome drops AAC targets for now, so only Opus is offered.
        let opus = knobs.transcoding && (info["transcodingProfiles"] as? [[String: Any]] ?? []).contains { $0["audioCodec"] as? String == "opus" }
        let cap = info["maxTranscodingAudioBitrate"] as? Int ?? 0
        let target = min(cap > 0 ? cap : 128_000, limit > 0 ? limit : .max)
        var decision: [String: Any] = [
            "canDirectPlay": direct, "canTranscode": opus,
            "sourceStream": ["protocol": "http", "container": spec.format == .opus ? "ogg" : codec, "codec": codec, "audioChannels": 2,
                             "audioBitrate": bitrate, "audioSamplerate": spec.rate, "audioBitdepth": spec.format == .flac ? spec.bits : 0] as [String: Any],
        ]
        if !direct { decision["transcodeReason"] = [limit > 0 && bitrate > limit ? "audio bitrate not supported" : "container not supported"] }
        if opus {
            decision["transcodeStream"] = ["protocol": "http", "container": "ogg", "codec": "opus", "audioChannels": 2,
                                           "audioBitrate": target, "audioSamplerate": 48_000] as [String: Any]
        }
        if direct || opus { decision["transcodeParams"] = direct ? "raw" : "opus.\(target / 1000)" }
        return Self.success(("transcodeDecision", decision))
    }

    /// Errors here are HTTP statuses, not Subsonic answers.
    func transcodeStream(_ r: Request, knobs: State) async -> HTTPResponse {
        guard let id = r.value("mediaId"), let params = r.value("transcodeParams") else { return HTTPResponse(status: 400) }
        guard let song = library.song(id) else { return HTTPResponse(status: 404) }
        if params == "raw" {
            var response = await file(AudioStore.Key(spec: song.audio), type: song.audio.format.contentType, request: r)
            response.ranges = knobs.ranges
            return response
        }
        let parts = params.split(separator: ".")
        guard parts.count == 2, parts[0] == "opus", let rate = Int(parts[1]), knobs.transcoding else { return HTTPResponse(status: 400) }
        return await transcoded(song, to: .opus, bitRate: rate, offset: r.value("offset").flatMap(Int.init) ?? 0, request: r)
    }
}
