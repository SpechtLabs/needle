import Foundation

/// Where the songs of a record lie on a strip: each as wide as it is long.
///
/// A song too short to be seen gets a minimum width, and the others give up a little for it.
public struct StripLayout: Sendable, Equatable {
    public struct Band: Sendable, Equatable { public var x: Double, width: Double, seconds: Double; public var end: Double { x + width } }
    public struct Place: Sendable, Equatable {
        public var index: Int, seconds: Double
        public init(index: Int, seconds: Double) { self.index = index; self.seconds = seconds }
    }
    public private(set) var bands: [Band] = []

    public init(seconds: [Double], width: Double, gap: Double = 2, minimum: Double = 3) {
        guard !seconds.isEmpty, width > 0 else { return }
        let lengths = seconds.map { max(0.001, $0) }, n = Double(lengths.count)
        // Many songs on little room: first the gaps shrink, then the minimum goes.
        let gap = min(gap, width / n / 3), room = width - gap * (n - 1), least = min(minimum, room / n)
        var isShort = [Bool](repeating: false, count: lengths.count), scale = 0.0
        while true {
            let short = isShort.filter(\.self).count, long = zip(lengths, isShort).reduce(0) { $1.1 ? $0 : $0 + $1.0 }
            scale = long > 0 ? (room - Double(short) * least) / long : 0
            let more = lengths.indices.filter { !isShort[$0] && lengths[$0] * scale < least - 1e-9 }
            if more.isEmpty { break }
            for i in more { isShort[i] = true }
        }
        var x = 0.0
        for (i, s) in lengths.enumerated() {
            let w = isShort[i] ? least : s * scale
            bands.append(Band(x: x, width: w, seconds: s)); x += w + gap
        }
    }

    public func x(of p: Place) -> Double? {
        guard bands.indices.contains(p.index) else { return nil }
        let b = bands[p.index]
        return b.x + b.width * min(1, max(0, p.seconds / b.seconds))
    }

    /// The place under a finger. Between two songs and past the ends it's the nearest one.
    public func place(at x: Double) -> Place? {
        guard let i = bands.lastIndex(where: { $0.x <= x }) ?? bands.indices.first else { return nil }
        let b = bands[i]
        // The last moment of a song would be over at once.
        return Place(index: i, seconds: min(max(0, (x - b.x) / b.width) * b.seconds, max(0, b.seconds - 1)))
    }
}
