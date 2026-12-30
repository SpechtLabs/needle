import OpenSubsonic
import SwiftUI

/// The small sleeve of a song in a list.
struct Thumb: View {
    var album: Album?
    @ScaledMetric(relativeTo: .body) private var scaled = Fit.cover
    var body: some View { let side = min(scaled, Fit.cover * 1.5); Cover(album: album).frame(width: side, height: side).clipShape(.rect(cornerRadius: 3)) }
}

extension Say {
    static var device: String {
        #if os(macOS)
        "Mac"
        #else
        UIDevice.current.userInterfaceIdiom == .pad && !Staging.isDuo ? "iPad" : "iPhone"
        #endif
    }
}
