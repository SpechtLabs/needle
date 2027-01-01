import AppCore
import Library
import OpenSubsonic
import SwiftUI

struct NewPlaylistPage: View {
    @Environment(AppModel.self) private var model
    @Environment(Place.self) private var place
    @State private var name = ""
    @FocusState private var isFocused: Bool
    #if os(iOS)
    private static let side = Fit.side
    private static let top = Fit.isPad ? 72.0 : 0
    #else
    private static let side = Fit.margin
    private static let top = Head<EmptyView>.top
    #endif
    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            TextField("Name this playlist", text: $name).textFieldStyle(.plain).headline(Head<EmptyView>.size).focused($isFocused).onSubmit { place.name(name) }.leaves { place.name("") }
            #if os(iOS)
            Text("Then you type the songs you want in it.").foregroundStyle(.secondary)
            Button { place.name(name) } label: { Text("Make Playlist").frame(maxWidth: .infinity, minHeight: 36) }.buttonStyle(BigButton(ink: .primary, ground: .page, isPrimary: true)).frame(maxWidth: 420).disabled(name.trimmingCharacters(in: .whitespaces).isEmpty).padding(.top, 12)
            #else
            Text("Return keeps the name. Then you type songs into it.").foregroundStyle(.secondary)
            #endif
            if model.composer.isPossible, !place.startsWithSongs { Button("Or Describe It") { place.describe(name) }.buttonStyle(.plain).fontWeight(.medium).frame(minHeight: 44).contentShape(.rect) }
        }
        .padding(.top, Self.top).padding(.horizontal, Self.side).frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
        .onAppear { isFocused = true }
    }
}

private extension View {
    func leaves(_ body: @escaping () -> Void) -> some View {
        #if os(macOS)
        onExitCommand(perform: body)
        #else
        onKeyPress(.escape) { body(); return .handled }
        #endif
    }
}
