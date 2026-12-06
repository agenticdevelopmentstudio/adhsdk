import Foundation
import AIPluginKit

/// LLM plugin for the Google Gemini `generateContent` API.
///
/// Foundation-only: describes the HTTP request and decodes the JSON reply. The
/// host owns transport, settings UI, and the API key. Tools are native: the
/// context's tools go out as `functionDeclarations`, a stored tool call goes
/// back as a `functionCall` part and its result as a `functionResponse` part,
/// and the reply's `functionCall` parts come back as `toolUse` events.
public final class GooglePlugin: NSObject, AIPlugin, @unchecked Sendable {

    public override init() { super.init() }

    public func buildRequest(_ context: AIChatContext) throws -> AIRequestSpec {
        guard let apiKey = context.config.apiKey, !apiKey.isEmpty else {
            throw PluginError.missingAPIKey
        }
        let model = context.model.isEmpty ? "gemini-2.0-flash" : context.model

        var components = URLComponents()
        components.scheme = "https"
        components.host = "generativelanguage.googleapis.com"
        components.path = "/v1beta/models/\(model):generateContent"
        components.queryItems = [URLQueryItem(name: "key", value: apiKey)]
        guard let url = components.url else { throw PluginError.invalidURL }

        var body: [String: Any] = [
            "contents": Self.contents(context.messages),
            "generationConfig": ["maxOutputTokens": context.maxTokens]
        ]
        if let systemPrompt = context.systemPrompt, !systemPrompt.isEmpty {
            body["systemInstruction"] = ["parts": [["text": systemPrompt]]]
        }
        if !context.tools.isEmpty {
            body["tools"] = [["functionDeclarations": try context.tools.map(Self.functionDeclaration)]]
        }

        return .http(
            method: .post,
            url: url,
            headers: ["content-type": "application/json"],
            body: try JSONSerialization.data(withJSONObject: body)
        )
    }

    /// The conversation as Gemini `contents`. A tool call is a `functionCall`
    /// part of the model's turn and its result a `functionResponse` part of the
    /// user's; consecutive messages with the same role share one content, so a
    /// round's calls (and their results) travel together as Gemini expects.
    static func contents(_ messages: [AIChatMessage]) -> [[String: Any]] {
        var toolNames: [String: String] = [:]
        var out: [[String: Any]] = []
        for message in messages {
            let role: String
            let part: [String: Any]
            switch message.role {
            case .system:
                continue
            case .user:
                role = "user"
                part = ["text": message.content]
            case .assistant:
                role = "model"
                part = ["text": message.content]
            case .toolUse:
                let name = message.toolName ?? ""
                if let id = message.toolUseId { toolNames[id] = name }
                var call: [String: Any] = ["name": name, "args": object(message.toolArgumentsJSON) ?? [:]]
                if let id = wireId(message.toolUseId) { call["id"] = id }
                role = "model"
                part = ["functionCall": call]
            case .toolResult:
                var response: [String: Any] = [
                    "name": message.toolUseId.flatMap { toolNames[$0] } ?? message.toolName ?? "",
                    "response": object(Data(message.content.utf8)) ?? ["result": message.content]
                ]
                if let id = wireId(message.toolUseId) { response["id"] = id }
                role = "user"
                part = ["functionResponse": response]
            }
            if var last = out.last, last["role"] as? String == role {
                last["parts"] = (last["parts"] as? [[String: Any]] ?? []) + [part]
                out[out.count - 1] = last
            } else {
                out.append(["role": role, "parts": [part]])
            }
        }
        return out
    }

    static func functionDeclaration(_ tool: AIToolSpec) throws -> [String: Any] {
        guard let schema = object(tool.parametersJSONSchema) else {
            throw PluginError.invalidToolSchema(tool.name)
        }
        return ["name": tool.name, "description": tool.description, "parametersJsonSchema": schema]
    }

    /// A call id Gemini gave, sent back so its response matches. One the decoder
    /// made up for a call Gemini left unnamed stays on this side of the wire.
    static func wireId(_ id: String?) -> String? {
        guard let id, !id.isEmpty, !id.hasPrefix(GeminiReplyDecoder.localCallIdPrefix) else { return nil }
        return id
    }

    static func object(_ data: Data?) -> [String: Any]? {
        guard let data, !data.isEmpty else { return nil }
        return (try? JSONSerialization.jsonObject(with: data)) as? [String: Any]
    }

    public func makeDecoder() -> any AIStreamDecoder { GeminiReplyDecoder() }

    public func describeError(status: Int, body: Data) -> String? {
        GeminiReplyDecoder.parseErrorMessage(from: body)
    }

    enum PluginError: Error, LocalizedError {
        case missingAPIKey
        case invalidURL
        case invalidToolSchema(String)

        var errorDescription: String? {
            switch self {
            case .missingAPIKey: return "A Google API key is required."
            case .invalidURL: return "The Gemini API URL is invalid."
            case .invalidToolSchema(let name):
                return "The tool \"\(name)\" has a parameter schema that is not a JSON object."
            }
        }
    }
}

/// Buffers a full Gemini `generateContent` JSON response and emits the reply on
/// `finish()`: the text parts as `textDelta`, each `functionCall` part as
/// `toolUse`, and `end` with the candidate's `finishReason`.
final class GeminiReplyDecoder: AIStreamDecoder {

    /// Starts the id given to a `functionCall` that arrived without one.
    static let localCallIdPrefix = "gemini-local-"

    private var buffer = Data()

    func consume(_ data: Data) -> [AIStreamEvent] {
        buffer.append(data)
        return []
    }

    func finish() -> [AIStreamEvent] {
        Self.events(from: buffer)
    }

    static func events(from data: Data) -> [AIStreamEvent] {
        guard let json = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
              let candidates = json["candidates"] as? [[String: Any]],
              let first = candidates.first,
              let content = first["content"] as? [String: Any],
              let parts = content["parts"] as? [[String: Any]] else {
            return [.textDelta(parseReply(from: data)), .end(stopReason: nil)]
        }
        var events: [AIStreamEvent] = []
        let text = parts.compactMap { $0["thought"] as? Bool == true ? nil : $0["text"] as? String }.joined()
        if !text.isEmpty { events.append(.textDelta(text)) }
        for part in parts {
            guard let call = part["functionCall"] as? [String: Any], let name = call["name"] as? String else {
                continue
            }
            let args = call["args"] as? [String: Any] ?? [:]
            let given = (call["id"] as? String).flatMap { $0.isEmpty ? nil : $0 }
            events.append(.toolUse(
                id: given ?? localCallIdPrefix + UUID().uuidString,
                name: name,
                argumentsJSON: (try? JSONSerialization.data(withJSONObject: args)) ?? Data("{}".utf8)))
        }
        if events.isEmpty { events.append(.textDelta(parseReply(from: data))) }
        events.append(.end(stopReason: first["finishReason"] as? String))
        return events
    }

    static func parseReply(from data: Data) -> String {
        guard let json = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
              let candidates = json["candidates"] as? [[String: Any]],
              let first = candidates.first,
              let content = first["content"] as? [String: Any],
              let parts = content["parts"] as? [[String: Any]],
              let firstPart = parts.first,
              let text = firstPart["text"] as? String else {
            return "(Unable to parse response)"
        }
        return text
    }

    static func parseErrorMessage(from data: Data) -> String? {
        guard let json = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
              let error = json["error"] as? [String: Any],
              let message = error["message"] as? String else {
            return nil
        }
        return message
    }
}
