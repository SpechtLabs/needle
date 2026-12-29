import Foundation
import OpenSubsonic
import Playback
import Security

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

public struct Settings: Codable, Sendable, Equatable {
    public var server: Server?
    public var quality = Quality()
    /// Copies of kept albums: the file as it is, or something smaller.
    public var keepsOriginals = true
    /// For everything nobody asked to keep, in bytes.
    public var cacheLimit = 20 << 30
    /// Loads the albums heard last by itself, on networks that cost nothing.
    public var loadsRecent = true
    /// Mac: sets the output to the song's sample rate while it plays.
    public var matchesOutputRate = true
    /// Plays an album that hasn't been heard for long when the queue runs out.
    public var goesOn = true
    public init() {}

    // A setting that a newer or older version doesn't know mustn't cost the others.
    public init(from d: any Decoder) throws {
        let c = try d.container(keyedBy: CodingKeys.self), z = Settings()
        func get<T: Decodable>(_ k: CodingKeys, _ or: T) -> T { (try? c.decodeIfPresent(T.self, forKey: k)) ?? or }
        server = get(.server, nil as Server?); quality = get(.quality, z.quality); keepsOriginals = get(.keepsOriginals, z.keepsOriginals)
        cacheLimit = get(.cacheLimit, z.cacheLimit); loadsRecent = get(.loadsRecent, z.loadsRecent); matchesOutputRate = get(.matchesOutputRate, z.matchesOutputRate)
        goesOn = get(.goesOn, z.goesOn)
    }
}
