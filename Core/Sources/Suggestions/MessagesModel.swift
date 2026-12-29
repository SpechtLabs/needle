import Foundation
import OpenSubsonic

/// Asks a model behind the Messages API: Claude, or a local server that speaks the same (Ollama, LM Studio, llama.cpp).
///
/// The whole library goes along in one request, so the model picks from everything instead of searching bit by bit.
/// A library of a few thousand songs is tens of thousands of characters. It comes first and never changes between two requests, so the
/// server can keep it for the next one.
public struct MessagesModel: Suggester {
    public static let claude = URL(string: "https://api.anthropic.com")!
    public var address: URL, key: String, model: String
    private let session: URLSession

    public init(address: URL = Self.claude, key: String, model: String) {
        self.address = address; self.key = key; self.model = model
        let c = URLSessionConfiguration.ephemeral
        c.timeoutIntervalForRequest = 180; c.httpCookieStorage = nil
        // The key goes to the address somebody typed in, and nowhere else.
        session = URLSession(configuration: c, delegate: NoRedirects(), delegateQueue: nil)
    }

    /// More text than this is refused rather than cut without a word.
    static let limit = 1_500_000

    public func suggest(_ r: SuggestionRequest) async throws -> [Suggestion] {
        let list = Listing(r.albums)
        guard list.text.count < Self.limit else { throw SuggestionError("The library is too large to send in one request.") }
        let (data, response) = try await load(request(r, list))
        guard let status = (response as? HTTPURLResponse)?.statusCode else { throw SuggestionError("The model's address didn't answer.") }
        guard status == 200 else { throw SuggestionError(Self.sentence(status, model)) }
        guard let reply = try? JSONDecoder().decode(Reply.self, from: data) else { throw SuggestionError("The model's answer couldn't be read.") }
        switch reply.stop_reason {
        case "refusal": throw SuggestionError("The model declined to answer.")
        case "max_tokens", "model_context_window_exceeded": throw SuggestionError("The library or the answer was too long for \(model).")
        case "schema_enforcement_failed": throw SuggestionError("The model's answer had the wrong form. Try again.")
        default: break
        }
        guard let picks = Answer.picks(in: reply.content.compactMap { $0.type == "text" ? $0.text : nil }.joined()) else { throw SuggestionError("The model's answer couldn't be read.") }
        return Answer.check(picks, list.songs, r)
    }

    private struct Reply: Decodable { struct Block: Decodable { var type: String, text: String? }; var content: [Block], stop_reason: String? }

    func request(_ r: SuggestionRequest, _ list: Listing) throws -> URLRequest {
        let isClaude = address.host() == Self.claude.host()
        var q = URLRequest(url: address.appending(path: "v1/messages"))
        q.httpMethod = "POST"
        q.setValue("application/json", forHTTPHeaderField: "Content-Type")
        q.setValue("2026-10-21", forHTTPHeaderField: "anthropic-version")
        if !key.isEmpty { q.setValue(key, forHTTPHeaderField: "x-api-key") }
        let pick: [String: Any] = ["type": "object", "additionalProperties": false, "required": ["song", "reason"],
                                   "properties": ["song": ["type": "integer", "description": "The song's number in the library"], "reason": ["type": "string"]]]
        let schema: [String: Any] = ["type": "object", "additionalProperties": false, "required": ["songs"], "properties": ["songs": ["type": "array", "items": pick]]]
        var body: [String: Any] = [
            "model": model, "max_tokens": 16_000,
            "system": [
                ["type": "text", "text": Prompt.rules(r.count) + "\n\nAnswer with JSON only: {\"songs\": [{\"song\": 12, \"reason\": \"…\"}]}, where song is the number in front of the title."],
                ["type": "text", "text": "The library. A line with # is an album: artist, title, year, genres. Its songs follow, each with its number.\n\n" + list.text, "cache_control": ["type": "ephemeral"]],
            ],
            "messages": [["role": "user", "content": Prompt.playlist(r) { s in "\(list.number(s).map(String.init) ?? "-") \(Listing.line(s.title)) | \(Listing.line(s.artist ?? ""))" }]],
        ]
        // A choice from a list needs little thought, and somebody is waiting for it.
        body["output_config"] = ["effort": "low", "format": ["type": "json_schema", "schema": schema]]
        if isClaude { body["fallbacks"] = "default"; q.setValue("server-side-fallback-2026-07-01", forHTTPHeaderField: "anthropic-beta") }
        q.httpBody = try JSONSerialization.data(withJSONObject: body, options: [.sortedKeys, .withoutEscapingSlashes])
        return q
    }

    private func load(_ q: URLRequest) async throws -> (Data, URLResponse) {
        do { return try await session.data(for: q) } catch is CancellationError { throw CancellationError() } catch let e as URLError {
            if e.code == .cancelled { throw CancellationError() }
            throw SuggestionError(e.code == .timedOut ? "The model took too long." : "The model at \(address.host() ?? "that address") can't be reached.")
        }
    }

    static func sentence(_ status: Int, _ model: String) -> String {
        switch status {
        case 300..<400: "The model's address points somewhere else. Enter the final address."
        case 401, 403: "The key wasn't accepted."
        case 402: "The account behind the key has no credit left."
        case 404: "There's no model called \(model) at that address."
        case 413: "The library is too large for \(model)."
        case 429: "Too many requests. Wait a minute and try again."
        case 500...: "The model has trouble right now (\(status)). Try again later."
        default: "The model didn't accept the request (\(status))."
        }
    }
}

private final class NoRedirects: NSObject, URLSessionTaskDelegate {
    func urlSession(_ s: URLSession, task: URLSessionTask, willPerformHTTPRedirection r: HTTPURLResponse, newRequest: URLRequest) async -> URLRequest? { nil }
}
