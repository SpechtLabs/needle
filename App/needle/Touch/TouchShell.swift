#if os(iOS)
import AppCore
import OpenSubsonic
import SwiftUI

/// A stand-in until the iPad's layout is decided: playlists, their songs and what plays, so that the target builds and
/// plays. None of it is the design.
struct Shell: View {
    @Environment(AppModel.self) private var model
    var body: some View {
        NavigationStack {
            List(model.playlists) { p in NavigationLink(p.name, value: p.id) }
                .navigationTitle("Playlists")
                .navigationDestination(for: String.self) { id in
                    if let p = model.playlists.first(where: { $0.id == id }) {
                        let songs = model.songs(p)
                        List(Array(songs.enumerated()), id: \.offset) { i, s in
                            Button { run { await model.play(QueueSource(.playlist, id: p.id, title: p.name), songs, at: i) } } label: { Names(song: s, isNow: model.isNow(s)) }.buttonStyle(.plain)
                        }
                        .navigationTitle(p.name)
                    }
                }
        }
        .safeAreaInset(edge: .bottom) { if let s = model.currentSong { VStack { Names(song: s); SeekBar(); Transport() }.padding().background(.regularMaterial) } }
    }
}
#endif
