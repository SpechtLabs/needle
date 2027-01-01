import Foundation
import OpenSubsonic
import Playback
import Security
import Suggestions

/// Where the music is and how to sign in. Secrets aren't in here; they're in the keychain.
public struct Server: Codable, Sendable, Hashable {
    public enum SignIn: String, Codable, Sendable, CaseIterable { case none, password, apiKey }
    public var address: URL
    public var signIn: SignIn
    public var user: String
    public init(address: URL, signIn: SignIn = .none, user: String = "") { self.address = address; self.signIn = signIn; self.user = user }

    /// Accepts what people type: with or without scheme, spaces around it, a slash at the end.
    public static func address(from text: String) -> URL? {
        var t = text.trimmingCharacters(in: .whitespacesAndNewlines)
        while t.hasSuffix("/") { t.removeLast() }
        if t.hasSuffix("/rest") { t.removeLast(5) }
        guard !t.isEmpty else { return nil }
        if !t.contains("://") { t = "https://" + t }
        guard let u = URL(string: t), ["http", "https"].contains(u.scheme), let h = u.host(), !h.isEmpty else { return nil }
        return u
    }

    func credentials(_ secret: String?) -> Credentials {
        switch signIn {
        case .none: .none
        case .password: .password(user: user, password: secret ?? "")
        case .apiKey: .apiKey(secret ?? "")
        }
    }
}

public protocol SecretStore: Sendable {
    func secret(for server: Server) -> String?
    func set(_ secret: String?, for server: Server)
}

public struct Keychain: SecretStore {
    public init() {}
    private func query(_ s: Server) -> [CFString: Any] {
        [kSecClass: kSecClassGenericPassword, kSecAttrService: "needle", kSecAttrAccount: "\(s.signIn.rawValue) \(s.user) \(s.address.absoluteString)"]
    }
    public func secret(for s: Server) -> String? {
        var q = query(s), out: CFTypeRef?
        q[kSecReturnData] = true
        guard SecItemCopyMatching(q as CFDictionary, &out) == errSecSuccess, let d = out as? Data else { return nil }
        return String(decoding: d, as: UTF8.self)
    }
    public func set(_ secret: String?, for s: Server) {
        SecItemDelete(query(s) as CFDictionary)
        guard let secret else { return }
        var q = query(s)
        q[kSecValueData] = Data(secret.utf8)
        // Music has to go on with a locked phone.
        q[kSecAttrAccessible] = kSecAttrAccessibleAfterFirstUnlock
        SecItemAdd(q as CFDictionary, nil)
    }
}

/// Who suggests songs for a playlist. Nobody, until somebody chooses: with an address, titles leave the device.
public struct SuggestionSource: Codable, Sendable, Equatable {
    public enum Kind: String, Codable, Sendable { case off, apple, address }
    public var kind = Kind.off, address = MessagesModel.claude, model = "claude-opus-5-6"
    public init() {}
    /// Where the key lies in the keychain.
    var place: Server { Server(address: address, signIn: .apiKey, user: "suggestions") }
}

public struct Settings: Codable, Sendable, Equatable {
    public var server: Server?
    public var quality = Quality()
    /// Copies of what's kept: the file as it is, or something smaller.
    public var keepsOriginals = true
    /// For everything nobody asked to keep, in bytes.
    public var cacheLimit = 20 << 30
    /// Loads the playlists and albums put on last by itself, on networks that cost nothing.
    public var loadsRecent = true
    /// Mac: sets the output to the song's sample rate while it plays.
    public var matchesOutputRate = true
    public var suggestions = SuggestionSource()
    /// Mac: needle's own volume, 0 to 1.
    public var volume = 1.0
    /// The web player's server, if it isn't at the address of the music. Devices find each other through it.
    public var relay: URL?
    public init() {}

    // A setting that a newer or older version doesn't know mustn't cost the others.
    public init(from d: any Decoder) throws {
        let c = try d.container(keyedBy: CodingKeys.self), z = Settings()
        func get<T: Decodable>(_ k: CodingKeys, _ or: T) -> T { (try? c.decodeIfPresent(T.self, forKey: k)) ?? or }
        server = get(.server, nil as Server?); quality = get(.quality, z.quality); keepsOriginals = get(.keepsOriginals, z.keepsOriginals)
        cacheLimit = get(.cacheLimit, z.cacheLimit); loadsRecent = get(.loadsRecent, z.loadsRecent); matchesOutputRate = get(.matchesOutputRate, z.matchesOutputRate)
        suggestions = get(.suggestions, z.suggestions); volume = min(1, max(0, get(.volume, z.volume))); relay = get(.relay, nil as URL?)
    }
}
