import AppCore
import OpenSubsonic
import SwiftUI

// What a playlist that isn't saved yet says about itself, the same on every device.

extension Composer {
    /// "12 songs · 45 minutes", or why there's less.
    func standing(_ d: Draft) -> String {
        let n = Say.count(d.songIDs.count, "song")
        if d.waits != nil { return "Next" }
        if writing == d.id { return d.songIDs.isEmpty ? "Being written" : "\(n) so far" }
        if d.trouble?.did == true { return "Broke off after \(n)" }
        if d.songIDs.isEmpty { return d.trouble == nil ? "No songs in it" : "Broke off before the first song" }
        return "\(n) · \(Say.length(songs(d).reduce(0) { $0 + ($1.duration ?? 0) }))"
    }
}
