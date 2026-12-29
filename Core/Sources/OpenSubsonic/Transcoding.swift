import Foundation

/// What a player can handle, sent to the server so it can decide whether to convert.
public struct ClientCapabilities: Sendable, Codable, Hashable {
    public struct DirectPlay: Sendable, Codable, Hashable {
        /// Empty means any.
        public var containers: [String]
        /// Empty means any.
        public var audioCodecs: [String]
        public var protocols: [String]
        public var maxAudioChannels: Int?
        public init(containers: [String], audioCodecs: [String], protocols: [String] = ["http"], maxAudioChannels: Int? = nil) {
            self.containers = containers; self.audioCodecs = audioCodecs; self.protocols = protocols; self.maxAudioChannels = maxAudioChannels
        }
    }

    public struct Transcoding: Sendable, Codable, Hashable {
        public var container: String
        public var audioCodec: String
        public var `protocol`: String
        public var maxAudioChannels: Int?
        public init(container: String, audioCodec: String, protocol: String = "http", maxAudioChannels: Int? = nil) {
            self.container = container; self.audioCodec = audioCodec; self.protocol = `protocol`; self.maxAudioChannels = maxAudioChannels
        }
    }

    public struct Limitation: Sendable, Codable, Hashable {
        public var name: String
        public var comparison: String
        public var values: [String]
        public var required: Bool
        public init(name: String, comparison: String, values: [String], required: Bool) {
            self.name = name; self.comparison = comparison; self.values = values; self.required = required
        }
    }

    public struct CodecProfile: Sendable, Codable, Hashable {
        public var type: String
        public var name: String
        public var limitations: [Limitation]
        public init(name: String, limitations: [Limitation], type: String = "AudioCodec") {
            self.type = type; self.name = name; self.limitations = limitations
        }
    }

    public var name: String
    public var platform: String
    /// Bits per second; nil means no limit.
    public var maxAudioBitrate: Int?
    public var maxTranscodingAudioBitrate: Int?
    public var directPlayProfiles: [DirectPlay]
    /// In order of preference.
    public var transcodingProfiles: [Transcoding]
    public var codecProfiles: [CodecProfile]

    public init(name: String = "needle", platform: String, maxAudioBitrate: Int? = nil, maxTranscodingAudioBitrate: Int? = nil,
                directPlayProfiles: [DirectPlay], transcodingProfiles: [Transcoding], codecProfiles: [CodecProfile] = []) {
        self.name = name; self.platform = platform
        self.maxAudioBitrate = maxAudioBitrate; self.maxTranscodingAudioBitrate = maxTranscodingAudioBitrate
        self.directPlayProfiles = directPlayProfiles; self.transcodingProfiles = transcodingProfiles; self.codecProfiles = codecProfiles
    }
}

public struct StreamDetails: Sendable, Codable, Hashable {
    public var `protocol`: String?
    public var container: String?
    public var codec: String?
    public var audioChannels: Int?
    /// Bits per second.
    public var audioBitrate: Int?
    public var audioProfile: String?
    public var audioSamplerate: Int?
    public var audioBitdepth: Int?

    public init(from decoder: any Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        self.protocol = c.words(.protocol)
        container = c.words(.container)
        codec = c.words(.codec)
        audioChannels = c.positive(.audioChannels)
        audioBitrate = c.positive(.audioBitrate)
        audioProfile = c.words(.audioProfile)
        audioSamplerate = c.positive(.audioSamplerate)
        audioBitdepth = c.positive(.audioBitdepth)
    }
}

public struct TranscodeDecision: Sendable, Codable, Hashable {
    public var canDirectPlay: Bool
    public var canTranscode: Bool
    public var transcodeReasons: [String]
    public var errorReason: String?
    /// Opaque; hand it back to `transcodeStreamURL`.
    public var transcodeParams: String?
    public var sourceStream: StreamDetails?
    public var transcodeStream: StreamDetails?

    enum CodingKeys: String, CodingKey {
        case canDirectPlay, canTranscode, transcodeReasons = "transcodeReason", errorReason, transcodeParams, sourceStream, transcodeStream
    }

    public init(from decoder: any Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        canDirectPlay = c.lax(.canDirectPlay) ?? false
        canTranscode = c.lax(.canTranscode) ?? false
        transcodeReasons = c.list(.transcodeReasons)
        errorReason = c.words(.errorReason)
        transcodeParams = c.words(.transcodeParams)
        sourceStream = c.lax(.sourceStream)
        transcodeStream = c.lax(.transcodeStream)
    }
}

extension Client {
    /// Needs the `transcoding` extension. It asks by POST but changes nothing, so read-only clients may call it.
    public func transcodeDecision(songID: String, capabilities: ClientCapabilities) async throws -> TranscodeDecision {
        var request = URLRequest(url: url("getTranscodeDecision", [.init(name: "mediaId", value: songID), .init(name: "mediaType", value: "song")]))
        request.httpMethod = "POST"
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        request.httpBody = try JSONEncoder().encode(capabilities)
        let data = try await send(request)
        let answer = try decode(data, as: Envelope<Payload<TranscodeDecision>>.self, key: "transcodeDecision")
        guard let decision = answer.body.payload?.value else { throw ClientError.notSubsonic }
        return decision
    }

    public nonisolated func transcodeStreamURL(songID: String, transcodeParams: String, offset: Int = 0) -> URL {
        var items: [URLQueryItem] = [.init(name: "mediaId", value: songID), .init(name: "mediaType", value: "song"),
                                     .init(name: "transcodeParams", value: transcodeParams)]
        if offset > 0 { items.append(.init("offset", offset)) }
        return url("getTranscodeStream", items)
    }
}
