import CoreGraphics
import SwiftUI

/// The colour a sleeve has along its edge, and an ink that can be read on it.
struct Ground: Equatable, Codable {
    var r: Double, g: Double, b: Double
    static let plain = Ground(r: 0.5, g: 0.5, b: 0.5)

    init(r: Double, g: Double, b: Double) { self.r = r; self.g = g; self.b = b }

    /// The most common colour along the border, averaged over what's close to it.
    init?(_ image: CGImage) {
        let n = 40
        var px = [UInt8](repeating: 0, count: n * n * 4)
        let drawn = px.withUnsafeMutableBytes { p -> Bool in
            guard let c = CGContext(data: p.baseAddress, width: n, height: n, bitsPerComponent: 8, bytesPerRow: n * 4, space: CGColorSpace(name: CGColorSpace.sRGB)!, bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue) else { return false }
            c.interpolationQuality = .medium; c.draw(image, in: CGRect(x: 0, y: 0, width: n, height: n)); return true
        }
        guard drawn else { return nil }
        var bins: [Int: (n: Int, r: Int, g: Int, b: Int)] = [:]
        for y in 0..<n { for x in 0..<n where x < 3 || y < 3 || x >= n - 3 || y >= n - 3 {
            let i = (y * n + x) * 4, r = Int(px[i]), g = Int(px[i + 1]), b = Int(px[i + 2])
            let old = bins[r / 40 * 100 + g / 40 * 10 + b / 40] ?? (0, 0, 0, 0)
            bins[r / 40 * 100 + g / 40 * 10 + b / 40] = (old.n + 1, old.r + r, old.g + g, old.b + b)
        } }
        guard let top = bins.values.max(by: { ($0.n, $0.r) < ($1.n, $1.r) }) else { return nil }
        let k = Double(top.n) * 255
        self.init(r: Double(top.r) / k, g: Double(top.g) / k, b: Double(top.b) / k)
    }

    private var light: Double {
        func l(_ v: Double) -> Double { v <= 0.04045 ? v / 12.92 : pow((v + 0.055) / 1.055, 2.4) }
        return 0.2126 * l(r) + 0.7152 * l(g) + 0.0722 * l(b)
    }
    var isDark: Bool { light < 0.18 }
    var color: Color { Color(.sRGB, red: r, green: g, blue: b) }
    var ink: Color { isDark ? .white : Color(.sRGB, white: 0.06) }
    /// Against its own ink, as WCAG counts it.
    private var contrast: Double { isDark ? 1.05 / (light + 0.05) : (light + 0.05) / 0.053 }

    /// In a dark room a bright sleeve doesn't light it up: the colour stays and gets deep. And text is always readable.
    func fitting(isDark dark: Bool) -> Ground {
        var c = self
        if dark {
            let top = max(r, g, b), low = min(r, g, b), colour = top > 0 ? (top - low) / top : 0, goal = min(top, 0.11 + 0.17 * colour)
            if top > 0 { let f = goal / top; c = Ground(r: r * f, g: g * f, b: b * f) }
        }
        let to = c.isDark ? 0.0 : 1.0
        for _ in 0..<20 where c.contrast < 5.5 { c = Ground(r: c.r + (to - c.r) * 0.06, g: c.g + (to - c.g) * 0.06, b: c.b + (to - c.b) * 0.06) }
        return c
    }
}
