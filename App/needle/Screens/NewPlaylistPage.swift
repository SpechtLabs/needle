import AppCore
import Library
import OpenSubsonic
import SwiftUI

struct NewPlaylistPage: View {
    @Environment(Place.self) private var place
    @State private var name = ""
    @FocusState private var isFocused: Bool
    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            TextField("Name this playlist", text: $name).textFieldStyle(.plain).headline(Head<EmptyView>.size).focused($isFocused).onSubmit { place.name(name) }.leaves { place.name("") }
            Text("Return keeps the name. Then you type songs into it.").foregroundStyle(.secondary)
        }
        .padding(.top, Head<EmptyView>.top).padding(.horizontal, Fit.margin).frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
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
