import Foundation

extension CodingUserInfoKey {
    static let payloadKey = CodingUserInfoKey(rawValue: "needle.payload")!
}

struct Failure: Sendable {
    var code: Int
    var message: String
}

/// The `subsonic-response` wrapper around every answer.
struct Envelope<P: Decodable>: Decodable {
    struct Body: Decodable {
        var failure: Failure?
        var info: ServerInfo
        var payload: P?

        init(from decoder: any Decoder) throws {
            let c = try decoder.container(keyedBy: AnyKey.self)
            let status = try c.decode(String.self, forKey: "status")
            info = try ServerInfo(from: decoder)
            switch status {
            case "ok": payload = try P(from: decoder)
            case "failed":
                let e = try? c.nestedContainer(keyedBy: AnyKey.self, forKey: "error")
                failure = Failure(code: e?.lax("code") ?? 0, message: e?.lax("message") ?? "")
            default: throw DecodingError.dataCorruptedError(forKey: "status", in: c, debugDescription: "unknown status")
            }
        }
    }

    var body: Body

    init(from decoder: any Decoder) throws {
        body = try decoder.container(keyedBy: AnyKey.self).decode(Body.self, forKey: "subsonic-response")
    }
}

/// What stands under the endpoint's own key.
struct Payload<T: Decodable>: Decodable {
    var value: T?

    init(from decoder: any Decoder) throws {
        let c = try decoder.container(keyedBy: AnyKey.self)
        let key = AnyKey(stringValue: decoder.userInfo[.payloadKey] as? String ?? "")
        value = try c.decodeIfPresent(T.self, forKey: key)
    }
}
