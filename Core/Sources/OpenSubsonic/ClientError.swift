import Foundation

/// Everything a call can fail with. No case carries an address or a credential.
public enum ClientError: Error, Sendable, Hashable {
    case unreachable
    case timedOut
    /// The address answers, but not as a Subsonic server does: a web page, a sign-in form, a 404.
    case notSubsonic
    case signedOut
    case notAllowed
    case notFound
    case server(code: Int, message: String)
    case readOnly
    case cancelled

    /// A short sentence for people.
    public var sentence: String {
        switch self {
        case .unreachable: "needle can't reach the server. Your downloads still play."
        case .timedOut: "The server is taking too long to answer. Your downloads still play."
        case .notSubsonic: "That address doesn't answer like a music server. Check it and try again."
        case .signedOut: "The server didn't accept the sign-in. Sign in again."
        case .notAllowed: "Your account isn't allowed to do that."
        case .notFound: "The server no longer has that."
        case .server: "The server ran into a problem. Try again in a moment."
        case .readOnly: "needle is only reading from this server, so nothing was changed."
        case .cancelled: "That was stopped before it finished."
        }
    }
}

extension ClientError: LocalizedError {
    public var errorDescription: String? { sentence }
}
