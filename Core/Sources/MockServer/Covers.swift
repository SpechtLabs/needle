import CoreGraphics
import Foundation
import ImageIO
import UniformTypeIdentifiers

enum Covers {
    private static let index: [String: String] = Bundle.module.url(forResource: "covers", withExtension: "json").flatMap { try? JSONDecoder().decode([String: String].self, from: Data(contentsOf: $0)) } ?? [:]

    /// The drawn sleeve of an invented album, if there's one.
    static func jpeg(artist: String, title: String, size: Int) -> Data? {
        guard let name = index["\(artist) | \(title)"],
              let url = Bundle.module.url(forResource: name, withExtension: "jpg") ?? Bundle.module.url(forResource: name, withExtension: "jpg", subdirectory: "covers"),
              let s = CGImageSourceCreateWithURL(url as CFURL, nil),
              let i = CGImageSourceCreateThumbnailAtIndex(s, 0, [kCGImageSourceCreateThumbnailFromImageAlways: true, kCGImageSourceThumbnailMaxPixelSize: min(max(size, 16), 1400)] as CFDictionary) else { return nil }
        let d = NSMutableData(), to = CGImageDestinationCreateWithData(d, UTType.jpeg.identifier as CFString, 1, nil)!
        CGImageDestinationAddImage(to, i, [kCGImageDestinationLossyCompressionQuality: 0.85] as CFDictionary)
        return CGImageDestinationFinalize(to) ? d as Data : nil
    }

    /// Draws a plain sleeve for albums without a drawn one. Nil gives the picture a server shows for an album that has none.
    static func png(_ cover: CatalogueFile.Cover?, size: Int) -> Data {
        let side = CGFloat(min(max(size, 16), 1500))
        let space = CGColorSpace(name: CGColorSpace.sRGB)!
        let c = CGContext(data: nil, width: Int(side), height: Int(side), bitsPerComponent: 8, bytesPerRow: 0, space: space,
                          bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)!
        let colors = (cover?.colors ?? ["#2a2a2a", "#4a4a4a", "#777777"]).map { hex -> CGColor in
            let v = Int(hex.dropFirst(), radix: 16) ?? 0
            return CGColor(colorSpace: space, components: [CGFloat(v >> 16) / 255, CGFloat(v >> 8 & 255) / 255, CGFloat(v & 255) / 255, 1])!
        }
        c.scaleBy(x: side / 100, y: side / 100)
        c.setFillColor(colors[0])
        c.fill(CGRect(x: 0, y: 0, width: 100, height: 100))
        let second = colors[1 % colors.count], third = colors[2 % colors.count]
        c.setFillColor(second)
        switch cover?.style ?? "disc" {
        case "sun":
            c.fillEllipse(in: CGRect(x: 22, y: 34, width: 56, height: 56))
            c.setFillColor(third)
            c.fill(CGRect(x: 0, y: 0, width: 100, height: 38))
        case "bands":
            c.fill(CGRect(x: 0, y: 52, width: 100, height: 18))
            c.setFillColor(third)
            c.fill(CGRect(x: 0, y: 24, width: 100, height: 8))
        case "stripes":
            for i in 0..<5 { c.fill(CGRect(x: CGFloat(i) * 20 + 6, y: 0, width: 7, height: 100)) }
            c.setFillColor(third)
            c.fill(CGRect(x: 0, y: 14, width: 100, height: 12))
        case "waves":
            for row in 0..<4 {
                for i in 0..<6 { c.fillEllipse(in: CGRect(x: CGFloat(i) * 20 - CGFloat(row % 2) * 10, y: CGFloat(row) * 14 - 8, width: 22, height: 22)) }
            }
            c.setFillColor(third)
            c.fillEllipse(in: CGRect(x: 62, y: 68, width: 18, height: 18))
        case "grid":
            for x in 0..<4 {
                for y in 0..<4 {
                    c.setFillColor((x + 2 * y) % 5 == 0 ? third : second)
                    c.fill(CGRect(x: 8 + x * 22, y: 8 + y * 22, width: 18, height: 18))
                }
            }
        case "dots":
            for x in 0..<5 { for y in 0..<5 { c.fillEllipse(in: CGRect(x: 6 + x * 19, y: 6 + y * 19, width: 12, height: 12)) } }
            c.setFillColor(third)
            c.fillEllipse(in: CGRect(x: 44, y: 44, width: 12, height: 12))
        case "moon":
            c.fillEllipse(in: CGRect(x: 30, y: 40, width: 44, height: 44))
            c.setFillColor(colors[0])
            c.fillEllipse(in: CGRect(x: 42, y: 48, width: 40, height: 40))
            c.setFillColor(third)
            c.fill(CGRect(x: 0, y: 14, width: 100, height: 2))
        default:
            c.fillEllipse(in: CGRect(x: 20, y: 20, width: 60, height: 60))
            c.setFillColor(third)
            c.fillEllipse(in: CGRect(x: 44, y: 44, width: 12, height: 12))
        }
        let data = NSMutableData()
        let destination = CGImageDestinationCreateWithData(data, UTType.png.identifier as CFString, 1, nil)!
        CGImageDestinationAddImage(destination, c.makeImage()!, nil)
        CGImageDestinationFinalize(destination)
        return data as Data
    }
}
