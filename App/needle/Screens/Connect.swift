import AppCore
import SwiftUI

/// The first screen: where the music is.
struct Connect: View {
    /// Starts the demo with invented music. Missing in the settings, where there's a server already.
    var demo: (() -> Void)?
    var done: () -> Void = {}
    @Environment(AppModel.self) private var model
    @State private var address = ""
    @State private var user = ""
    @State private var password = ""
    @State private var problem: String?
    @State private var isTrying = false
    @FocusState private var focus: Field?
    private enum Field { case address, user, password }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 0) {
                Text("Where's your music?").headline(44).lineLimit(2).minimumScaleFactor(0.7).padding(.bottom, 6).accessibilityAddTraits(.isHeader)
                Text("needle plays from your own Navidrome or another OpenSubsonic server.").foregroundStyle(.secondary).padding(.bottom, 28)
                field("Address") { TextField("Address", text: $address, prompt: Text(verbatim: "https://music.example")).focused($focus, equals: .address).submitLabel(.next).onSubmit { focus = .user }.plainAddress() }
                if let problem { Text(problem).font(.subheadline).foregroundStyle(.red).padding(.bottom, 16).accessibilityLabel("Problem: \(problem)") }
                field("Username") { TextField("Username", text: $user, prompt: Text("Leave empty if the server knows you")).focused($focus, equals: .user).submitLabel(.next).onSubmit { focus = .password }.plainName() }
                field("Password") { SecureField("Password", text: $password, prompt: Text("")).focused($focus, equals: .password).submitLabel(.go).onSubmit(connect).textContentType(.password) }
                Text("needle writes your playlists, hearts, ratings and plays to the server. It changes nothing else there.").small()
                #if os(iOS)
                VStack(spacing: 10) {
                    Button(isTrying ? "Connecting…" : problem == nil ? "Connect" : "Try Again", action: connect).buttonStyle(BigButton(ink: .primary, ground: .page, isPrimary: true)).disabled(isTrying || Server.address(from: address) == nil).keyboardShortcut(.defaultAction)
                    if let demo { Button("Look Around with Invented Music", action: demo).buttonStyle(BigButton(ink: .primary, ground: .page, isPrimary: false)) }
                }
                .padding(.vertical, 24)
                #else
                HStack(spacing: 14) {
                    Button(problem == nil ? "Connect" : "Try again", action: connect).buttonStyle(InkButton(isPrimary: true)).disabled(isTrying || Server.address(from: address) == nil).keyboardShortcut(.defaultAction)
                    if isTrying { ProgressView().controlSize(.small) }
                }
                .padding(.vertical, 22)
                if let demo { Button("Look around with invented music", action: demo).buttonStyle(.plain).underline().small() }
                #endif
            }
            .frame(maxWidth: 420, alignment: .leading).padding(24).frame(maxWidth: .infinity)
        }
        .defaultFocus($focus, .address)
        .onAppear { if let s = model.settings.server { address = s.address.absoluteString; user = s.user } }
    }

    #if os(iOS)
    private static let fieldHeight = 50.0
    #else
    private static let fieldHeight = 38.0
    #endif
    private func field(_ name: String, @ViewBuilder _ content: () -> some View) -> some View {
        VStack(alignment: .leading, spacing: 5) {
            Text(name).small().accessibilityHidden(true)
            content().textFieldStyle(.plain).padding(.horizontal, 14).frame(minHeight: Self.fieldHeight).background(.quaternary.opacity(0.6), in: .rect(cornerRadius: 12))
        }
        .padding(.bottom, 16)
    }

    private func connect() {
        guard let url = Server.address(from: address), !isTrying else { return }
        isTrying = true; problem = nil
        let name = user.trimmingCharacters(in: .whitespaces)
        run {
            problem = await model.use(Server(address: url, signIn: name.isEmpty ? .none : .password, user: name), secret: name.isEmpty ? nil : password)
            isTrying = false
            if problem == nil { password = ""; done() }
        }
    }
}
private extension View {
    func plainAddress() -> some View {
        #if os(iOS)
        keyboardType(.URL).textContentType(.URL).textInputAutocapitalization(.never).autocorrectionDisabled()
        #else
        autocorrectionDisabled()
        #endif
    }
    func plainName() -> some View {
        #if os(iOS)
        textContentType(.username).textInputAutocapitalization(.never).autocorrectionDisabled()
        #else
        textContentType(.username).autocorrectionDisabled()
        #endif
    }
}

/// While the library is read for the first time. What's already here can be played.
struct ReadingNote: View {
    @Environment(AppModel.self) private var model
    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text("Reading your library").font(.title2.bold())
            if let p = model.progress { Text("\(p.done) of \(p.of) albums.").small().monospacedDigit(); ProgressView(value: Double(p.done), total: Double(max(1, p.of))).tint(.primary) } else { ProgressView().controlSize(.small) }
        }
        .padding(28).frame(maxWidth: 420, maxHeight: .infinity, alignment: .top)
    }
}
