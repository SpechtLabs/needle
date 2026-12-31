import AppCore
import SwiftUI

/// The first screen. Every field can be typed on an iPhone nearby, which tvOS offers by itself.
struct SignIn: View {
    var demo: () -> Void
    @Environment(AppModel.self) private var model
    @State private var address = ""
    @State private var user = ""
    @State private var password = ""
    @State private var problem: String?
    @State private var isTrying = false

    var body: some View {
        HStack(alignment: .top, spacing: 140) {
            VStack(alignment: .leading, spacing: 26) {
                Text("Where's your music?").headline(104).padding(.bottom, 20)
                TextField("Address", text: $address, prompt: Text(verbatim: "Address, like music.example")).keyboardType(.URL).textContentType(.URL).accessibilityLabel("Address")
                TextField("Username", text: $user).textContentType(.username)
                SecureField("Password", text: $password).textContentType(.password)
                if let problem { Text(problem).font(.system(size: 29)).foregroundStyle(.red) }
                HStack(spacing: 30) {
                    Button(isTrying ? "Connecting…" : "Connect", action: connect).disabled(isTrying || Server.address(from: address) == nil)
                    Button("Look Around with Invented Music", action: demo)
                }
                .padding(.top, 10)
            }
            .textInputAutocapitalization(.never).autocorrectionDisabled().frame(width: 980)
            VStack(alignment: .leading, spacing: 12) {
                tip("Type on your iPhone", "A field here brings a keyboard up on an iPhone nearby, if it's signed in to the same Apple Account.")
                tip("Or say it", "Hold the Siri button and speak. Letters can be spelled one by one.")
                tip("What needle does there", "It plays from your own Navidrome or another OpenSubsonic server. Your playlists, hearts, ratings and plays are written to it, and nothing else.")
            }
            .padding(.top, 150)
        }
        .padding(.horizontal, 70).frame(maxWidth: .infinity, maxHeight: .infinity).background(Color.page.ignoresSafeArea())
        // A password that was changed elsewhere: everything but that is still right.
        .onAppear {
            guard let s = model.settings.server else { return }
            address = s.address.absoluteString; user = s.user
            if case .refused(let why) = model.connection { problem = why }
        }
    }
    private func tip(_ title: String, _ text: String) -> some View {
        VStack(alignment: .leading, spacing: 6) { Text(title).font(.system(size: 31, weight: .semibold)); Text(text).font(.system(size: 29)).foregroundStyle(.secondary) }.padding(.bottom, 24)
    }
    private func connect() {
        guard let url = Server.address(from: address), !isTrying else { return }
        isTrying = true; problem = nil
        let name = user.trimmingCharacters(in: .whitespaces)
        run {
            problem = await model.use(Server(address: url, signIn: name.isEmpty ? .none : .password, user: name), secret: name.isEmpty ? nil : password)
            isTrying = false; if problem == nil { password = "" }
        }
    }
}
