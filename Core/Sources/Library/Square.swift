import CoreGraphics
import Foundation
import ImageIO

/// Covers are shown square. One that isn't, like the wide picture of a video, gives its middle.
public enum Square {
    /// Width and height as they're shown, read without decoding the picture.
    static func size(_ d: Data) -> (w: Int, h: Int)? {
        guard let s = CGImageSourceCreateWithData(d as CFData, nil) else { return nil }
        return size(s)
    }
    private static func size(_ s: CGImageSource) -> (w: Int, h: Int)? {
        guard let p = CGImageSourceCopyPropertiesAtIndex(s, 0, nil) as? [CFString: Any], let w = p[kCGImagePropertyPixelWidth] as? Int, let h = p[kCGImagePropertyPixelHeight] as? Int, w > 0, h > 0 else { return nil }
        return (w, h)
    }

    public static func isSquare(_ d: Data) -> Bool { size(d).map { $0.w == $0.h } ?? true }

    /// How long the long side has to be for the short one to reach `side`. A banner doesn't get more than four times that.
    static func long(_ s: (w: Int, h: Int), for side: Int) -> Int {
        let a = max(s.w, s.h), b = min(s.w, s.h)
        return min(side * 4, (side * a + b - 1) / b)
    }

    /// The middle of the picture, decoded, at most `side` pixels wide.
    public static func image(_ d: Data, side: Int) -> CGImage? {
        guard let s = CGImageSourceCreateWithData(d as CFData, nil) else { return nil }
        let most = size(s).map { long($0, for: side) } ?? side
        guard let i = CGImageSourceCreateThumbnailAtIndex(s, 0, [kCGImageSourceCreateThumbnailFromImageAlways: true, kCGImageSourceThumbnailMaxPixelSize: most, kCGImageSourceShouldCacheImmediately: true, kCGImageSourceCreateThumbnailWithTransform: true] as CFDictionary) else { return nil }
        let n = min(i.width, i.height)
        return i.width == i.height ? i : i.cropping(to: CGRect(x: (i.width - n) / 2, y: (i.height - n) / 2, width: n, height: n))
    }
}
