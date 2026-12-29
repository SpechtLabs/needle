import Foundation

// Servers leave fields out, add values nobody has heard of and now and then send one broken item.
// None of that may cost the rest of the answer.

struct AnyKey: CodingKey, ExpressibleByStringLiteral {
    var stringValue: String
    var intValue: Int? { nil }
    init(stringValue: String) { self.stringValue = stringValue }
    init(stringLiteral value: String) { stringValue = value }
    init?(intValue: Int) { nil }
}

/// Accepts anything and keeps nothing.
struct Skipped: Decodable, Sendable {
    init(from decoder: any Decoder) throws {}
}

/// A list that drops the items it can't read. `count` still includes them, which paging needs.
struct Lossy<Element: Decodable>: Decodable {
    var items: [Element] = []
    var count = 0

    init(from decoder: any Decoder) throws {
        var c = try decoder.unkeyedContainer()
        while !c.isAtEnd {
            if let item = try? c.decode(Element.self) { items.append(item) } else { _ = try c.decode(Skipped.self) }
            count += 1
        }
    }
}

extension Lossy: Sendable where Element: Sendable {}

/// A list inside an object, such as `{"album": [...]}`. The server leaves the key out when the list is empty.
struct Listed<Element: Decodable & Sendable>: Decodable, Sendable {
    var items: [Element]
    var count: Int

    init(from decoder: any Decoder) throws {
        let c = try decoder.container(keyedBy: AnyKey.self)
        let list: Lossy<Element>? = c.allKeys.first.flatMap { c.lax($0) }
        items = list?.items ?? []
        count = list?.count ?? 0
    }
}

extension KeyedDecodingContainer {
    func lax<T: Decodable>(_ key: Key, as type: T.Type = T.self) -> T? {
        (try? decodeIfPresent(T.self, forKey: key)) ?? nil
    }

    func list<T: Decodable>(_ key: Key, of type: T.Type = T.self) -> [T] {
        lax(key, as: Lossy<T>.self)?.items ?? []
    }

    /// Text, also when the server sends a number, as it does for folder ids.
    func text(_ key: Key) -> String? {
        lax(key, as: String.self) ?? lax(key, as: Int.self).map(String.init)
    }

    /// Text that says something; the server sends empty strings for fields it has nothing for.
    func words(_ key: Key) -> String? {
        text(key).flatMap { $0.isEmpty ? nil : $0 }
    }

    /// The id without which an item is of no use.
    func identifier(_ key: Key) throws -> String {
        guard let id = words(key) else {
            throw DecodingError.dataCorruptedError(forKey: key, in: self, debugDescription: "no id")
        }
        return id
    }

    func whole(_ key: Key) -> Int? {
        lax(key, as: Int.self) ?? lax(key, as: Double.self).flatMap { Int(exactly: $0.rounded()) }
    }

    /// Zero stands for unknown, such as the bit depth of an MP3.
    func positive(_ key: Key) -> Int? {
        whole(key).flatMap { $0 > 0 ? $0 : nil }
    }

    /// Dates arrive as ISO 8601 with up to nine decimals. A date that was encoded from one of these models is a number.
    func date(_ key: Key) -> Date? {
        guard let text = lax(key, as: String.self) else { return lax(key, as: Date.self) }
        let parts = text.split(separator: ".", maxSplits: 1)
        var fraction = 0.0, plain = text
        if parts.count == 2 {
            let digits = parts[1].prefix { $0.isNumber }
            fraction = Double("0.\(digits)") ?? 0
            plain = String(parts[0] + parts[1].dropFirst(digits.count))
        }
        guard let date = try? Date(plain, strategy: .iso8601), date.timeIntervalSince1970 > 0 else { return nil }
        return date.addingTimeInterval(fraction)
    }

    /// Names sent as `[{"name": ...}]`; plain strings are what these models encode.
    func names(_ key: Key) -> [String] {
        list(key, of: Name.self).map(\.name)
    }
}

struct Name: Decodable {
    var name: String

    init(from decoder: any Decoder) throws {
        if let plain = try? decoder.singleValueContainer().decode(String.self) {
            name = plain
        } else {
            name = try decoder.container(keyedBy: AnyKey.self).decode(String.self, forKey: "name")
        }
    }
}
