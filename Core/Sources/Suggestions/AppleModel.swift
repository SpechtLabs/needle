import Foundation
#if !os(tvOS)
import FoundationModels
#endif
import OpenSubsonic

/// Asks the model that comes with Apple Intelligence. Nothing leaves the device and there's no key.
///
/// It only takes 4,096 tokens, question and answer together, so it can't see the library. needle picks some fifty
/// songs near the playlist first, by genre, artist and year, and the model chooses among those.
public struct AppleModel: Suggester {
    public init() {}

    #if os(tvOS)
    public static var problem: String? { "An Apple TV doesn't have Apple Intelligence." }
    public func suggest(_ r: SuggestionRequest) async throws -> [Suggestion] { throw SuggestionError(Self.problem!) }
    #else
    /// Nil when it can be used, otherwise what's in the way.
    public static var problem: String? {
        switch SystemLanguageModel.default.availability {
        case .available: nil
        case .unavailable(.appleIntelligenceNotEnabled): "Apple Intelligence is switched off in the system's settings."
        case .unavailable(.deviceNotEligible): "This device doesn't have Apple Intelligence."
        case .unavailable(.modelNotReady): "Apple's model is still being downloaded."
        case .unavailable: "Apple's model isn't available."
        }
    }

    @Generable struct Picks { @Guide(description: "The best fits, best first") var songs: [One] }
    @Generable struct One {
        @Guide(description: "The number in front of the title") var song: Int
        @Guide(description: "At most ten words: what connects it with the playlist") var reason: String
    }

    public func suggest(_ r: SuggestionRequest) async throws -> [Suggestion] {
        if let p = Self.problem { throw SuggestionError(p) }
        var size = 50
        while true {
            let near = Self.near(r, size)
            guard !near.isEmpty else { return [] }
            func line(_ s: Song) -> String { "\(Listing.line(s.title).prefix(60)) | \((s.artist ?? "").prefix(40))\(s.year.map { " | \($0)" } ?? "")" }
            var short = r; short.songs = r.songs.suffix(15)
            let ask = Prompt.playlist(short) { line($0) } + "\n\nChoose from these:\n" + near.enumerated().map { "\($0 + 1) \(line($1))" }.joined(separator: "\n")
            do {
                let a = try await LanguageModelSession(instructions: Prompt.rules(r.count)).respond(to: ask, generating: Picks.self).content
                return Answer.check(a.songs.map { .init(song: $0.song, reason: $0.reason) }, near, r)
            } catch LanguageModelSession.GenerationError.exceededContextWindowSize where size > 12 { size /= 2 }
            catch is CancellationError { throw CancellationError() }
            catch let e as LanguageModelSession.GenerationError { throw SuggestionError(Self.sentence(e)) }
        }
    }

    private static func sentence(_ e: LanguageModelSession.GenerationError) -> String {
        switch e {
        case .guardrailViolation, .refusal: "Apple's model declined to answer."
        case .unsupportedLanguageOrLocale: "Apple's model doesn't know one of the languages in this list."
        case .rateLimited, .concurrentRequests: "Apple's model is busy. Try again in a moment."
        default: "Apple's model couldn't answer."
        }
    }

    #endif

    /// Songs close to the playlist, at most three per artist so that one of them doesn't fill the list.
    static func near(_ r: SuggestionRequest, _ n: Int) -> [Song] {
        let genres = r.songs.flatMap(\.genres).reduce(into: [String: Double]()) { $0[$1.lowercased(), default: 0] += 1 / Double(max(1, r.songs.count)) }
        let artists = Set(r.songs.compactMap(\.artist)), here = Set(r.songs.map(\.id)), years = r.songs.compactMap(\.year)
        let wish = Set(r.wish.lowercased().split { !$0.isLetter && !$0.isNumber }.map(String.init).filter { $0.count > 2 })
        func score(_ s: Song) -> Double {
            var v = s.genres.reduce(0) { $0 + (genres[$1.lowercased()] ?? 0) }
            if let a = s.artist, artists.contains(a) { v += 0.5 }
            if let y = s.year, let d = years.map({ abs($0 - y) }).min() { v += 0.4 * max(0, 1 - Double(d) / 15) }
            let text = ([s.title, s.artist ?? "", s.album ?? ""] + s.genres).joined(separator: " ").lowercased()
            return v + Double(wish.count { text.contains($0) }) * 1.5
        }
        var per: [String: Int] = [:], out: [Song] = []
        let ranked = r.albums.flatMap(\.songs).filter { !here.contains($0.id) }.enumerated().map { (score($1), $0, $1) }.sorted { ($1.0, $0.1) < ($0.0, $1.1) }
        for (_, _, s) in ranked where out.count < n && per[s.artist ?? "", default: 0] < 3 { per[s.artist ?? "", default: 0] += 1; out.append(s) }
        return out
    }
}
