import Foundation
import OpenSubsonic
import Suggestions

extension AppModel {
    public enum Suggesting: Equatable, Sendable { case looking, found([Suggestion]), failed(String) }

    public var canSuggest: Bool { settings.suggestions.kind != .off }

    /// The key stays in the keychain; the settings file never sees it.
    public func setSuggestionKey(_ key: String) { secrets.set(key.isEmpty ? nil : key, for: settings.suggestions.place) }
    public var hasSuggestionKey: Bool { secrets.secret(for: settings.suggestions.place) != nil }

    /// Asks for songs that fit a playlist. Adds nothing by itself.
    public func suggest(for playlist: String, wish: String = "") async {
        guard let p = playlists.first(where: { $0.id == playlist }) else { return }
        let s = settings.suggestions, who: any Suggester
        switch s.kind {
        case .off: return
        case .apple: who = AppleModel()
        case .address: who = MessagesModel(address: s.address, key: secrets.secret(for: s.place) ?? "", model: s.model)
        }
        let run = UUID()
        suggestionRun = run; suggesting = .looking
        let result: Suggesting?
        do {
            let found = try await who.suggest(SuggestionRequest(name: p.name, songs: songs(p), wish: wish, albums: suggestible))
            result = found.isEmpty ? .failed("Nothing in the library seems to fit.") : .found(found)
        } catch let e as SuggestionError { result = .failed(e.sentence) } catch is CancellationError { result = nil } catch { result = .failed("The model couldn't answer.") }
        // Somebody may have closed the suggestions or asked again.
        if suggestionRun == run { suggesting = result }
    }
    /// The library without what somebody never wants to have suggested.
    private var suggestible: [Album] {
        catalogue.albums.compactMap { a in
            var b = a; b.songs = a.songs.filter { !isNeverSuggested($0) }
            return b.songs.isEmpty ? nil : b
        }
    }
    public func endSuggesting() { suggestionRun = nil; suggesting = nil }
}
