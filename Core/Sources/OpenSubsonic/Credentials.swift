import CryptoKit
import Foundation

/// How the server is told who is asking.
public enum Credentials: Sendable, Hashable {
    /// The server already recognises the person, for instance through a proxy in front of it.
    case none
    /// Sent as a salted token, never as the password itself.
    case password(user: String, password: String)
    case apiKey(String)

    var queryItems: [URLQueryItem] {
        switch self {
        case .none: return []
        case .password(let user, let password):
            let salt = (0..<12).map { _ in String("abcdefghijklmnopqrstuvwxyz0123456789".randomElement()!) }.joined()
            let token = Insecure.MD5.hash(data: Data((password + salt).utf8)).map { String(format: "%02x", $0) }.joined()
            return [URLQueryItem(name: "u", value: user), URLQueryItem(name: "t", value: token), URLQueryItem(name: "s", value: salt)]
        case .apiKey(let key): return [URLQueryItem(name: "apiKey", value: key)]
        }
    }

    /// The same for needle's own server, which lets Navidrome check it. An API key has no name in it, so that doesn't work there.
    public var header: String? {
        guard case .password = self, let json = try? JSONEncoder().encode(Dictionary(queryItems.map { ($0.name, $0.value ?? "") }) { a, _ in a }) else { return nil }
        return "Needle " + json.base64EncodedString().replacingOccurrences(of: "+", with: "-").replacingOccurrences(of: "/", with: "_").replacingOccurrences(of: "=", with: "")
    }

    /// The strings that must not show up in anything a person or a log gets to see.
    var secrets: [String] {
        switch self {
        case .none: []
        case .password(_, let password): [password]
        case .apiKey(let key): [key]
        }
    }
}

// Printing, string interpolation and `dump` must not reveal the secret.
extension Credentials: CustomStringConvertible, CustomDebugStringConvertible, CustomReflectable {
    public var description: String {
        switch self {
        case .none: "Credentials.none"
        case .password: "Credentials.password(hidden)"
        case .apiKey: "Credentials.apiKey(hidden)"
        }
    }
    public var debugDescription: String { description }
    public var customMirror: Mirror { Mirror(self, children: []) }
}
