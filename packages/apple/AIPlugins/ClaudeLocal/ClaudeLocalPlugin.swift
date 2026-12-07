import Foundation
import AIPluginKit

/// LLM plugin that runs Claude locally via the Claude Code CLI (`claude -p`).
///
/// Uses the user's existing Claude Code installation — no API key. Foundation-only:
/// it describes a *command* request (the CLI invocation plus the prompt on stdin)
/// and decodes the CLI's `stream-json` stdout: the reply as text deltas, the
/// model's summarized reasoning as thinking deltas when a thinking budget is
/// set, and the request's usage. The host owns the subprocess transport.
public final class ClaudeLocalPlugin: NSObject, AIPlugin, @unchecked Sendable {

    public override init() { super.init() }

    public func buildRequest(_ context: AIChatContext) throws -> AIRequestSpec {
        guard let claudePath = Self.findClaudeBinary() else {
            throw PluginError.notFound
        }

        let prompt = Self.buildPrompt(messages: context.messages)

        var environment = ProcessInfo.processInfo.environment
        let home = FileManager.default.homeDirectoryForCurrentUser.path
        // Mirrors ClaudeCLI.searchPath; this plugin links only AIPluginKit, so it keeps its own copy.
        let searchPaths = ["\(home)/.local/bin", "/usr/local/bin", "/opt/homebrew/bin"]
        environment["PATH"] = (searchPaths + [environment["PATH"] ?? "/usr/bin:/bin"]).joined(separator: ":")

        return .command(
            executableURL: URL(fileURLWithPath: claudePath),
            arguments: Self.commandArguments(model: context.model, systemPrompt: context.systemPrompt,
                                             disableBuiltInTools: context.config.builtInTools == "none",
                                             thinkingBudgetTokens: context.thinkingBudgetTokens),
            stdin: Data(prompt.utf8),
            environment: environment
        )
    }

    /// The `claude -p` flag list for one chat turn. Pure and independent of
    /// whether the CLI is installed, so the exact argument set is unit-testable
    /// on every machine — not only ones with the binary, where `buildRequest`
    /// would otherwise throw `.notFound` before assembling any arguments.
    ///
    /// Deliberately no `--max-turns` cap: the current Claude CLI intermittently
    /// exits non-zero with "Error: Reached max turns (1)" — sometimes returning
    /// no reply at all — even for a one-shot `-p` answer, which surfaces in chat
    /// as a generic failure. Let the CLI use its own turn budget for print mode.
    ///
    /// `disableBuiltInTools` passes `--tools ""` and `--strict-mcp-config`, so
    /// the CLI can neither read files or run commands itself nor reach the MCP
    /// servers in the user's Claude Code config when the host is supplying the
    /// tools. Without the second flag the model is offered every MCP tool the
    /// user has set up (a ticket tracker, say) and calls those natively instead
    /// of the host's prompted tools.
    ///
    /// `stream-json` with partial messages is what carries reasoning at all:
    /// the `text` format prints only the answer. A positive
    /// `thinkingBudgetTokens` turns thinking on with that budget and asks for
    /// it `summarized`, since the CLI otherwise streams thinking blocks with
    /// their text left out; anything else turns it off, so a request for no
    /// reasoning spends none.
    static func commandArguments(model: String, systemPrompt: String?,
                                 disableBuiltInTools: Bool = false,
                                 thinkingBudgetTokens: Int? = nil) -> [String] {
        var arguments = baseArguments
        if let budget = thinkingBudgetTokens, budget > 0 {
            arguments += ["--thinking", "enabled", "--thinking-display", "summarized",
                          "--max-thinking-tokens", String(budget)]
        } else {
            arguments += ["--thinking", "disabled"]
        }
        if disableBuiltInTools { arguments += ["--tools", "", "--strict-mcp-config"] }
        if !model.isEmpty { arguments += ["--model", model] }
        if let systemPrompt, !systemPrompt.isEmpty {
            arguments += ["--system-prompt", systemPrompt]
        }
        return arguments
    }

    /// The flags every turn starts with.
    static let baseArguments = ["-p", "--output-format", "stream-json", "--verbose", "--include-partial-messages"]

    public func makeDecoder() -> any AIStreamDecoder { ClaudeStreamJSONDecoder() }

    public func describeError(status: Int, body: Data) -> String? {
        let message = String(data: body, encoding: .utf8)?
            .trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
        guard !message.isEmpty else { return nil }
        return "claude -p failed: \(String(message.prefix(200)))"
    }

    // MARK: - Prompt assembly

    /// Builds a single prompt string from the conversation. A single user turn is
    /// passed through verbatim; multi-turn history is formatted so the CLI sees
    /// the full context.
    private static func buildPrompt(messages: [AIChatMessage]) -> String {
        let nonSystem = messages.filter { $0.role != .system }
        guard nonSystem.count > 1 else {
            return nonSystem.last?.content ?? ""
        }
        return nonSystem.map { message in
            switch message.role {
            case .user: return "Human: \(message.content)"
            case .assistant: return "Assistant: \(message.content)"
            case .system: return message.content
            case .toolUse: return "Assistant tool call: \(message.toolName ?? "")"
            case .toolResult: return "Tool result: \(message.content)"
            }
        }.joined(separator: "\n\n")
    }

    private static func findClaudeBinary() -> String? {
        let home = FileManager.default.homeDirectoryForCurrentUser.path
        let candidates = ["\(home)/.local/bin/claude", "/usr/local/bin/claude", "/opt/homebrew/bin/claude"]
        return candidates.first { FileManager.default.isExecutableFile(atPath: $0) }
    }

    enum PluginError: Error, LocalizedError {
        case notFound

        var errorDescription: String? {
            switch self {
            case .notFound: return "Claude CLI not found. Install Claude Code or check your PATH."
            }
        }
    }
}

/// Decodes the CLI's `--output-format stream-json --include-partial-messages`
/// stdout: one JSON object per line.
///
/// Only the `stream_event` deltas are the reply: `text_delta` becomes a text
/// delta and a non-empty `thinking_delta` a thinking delta (the CLI sends empty
/// ones when the thinking text is not displayed). The whole `assistant`
/// messages repeat what the deltas already carried and are skipped, as are
/// the CLI's own `system` lines. The `result` line ends the reply with its
/// usage and stop reason; a failed result that streamed no text (an unknown
/// model, say) answers its message as text, which is what the `text` format
/// printed for it.
final class ClaudeStreamJSONDecoder: AIStreamDecoder {

    private var buffer = Data()
    private var streamedText = false
    private var ended = false

    func consume(_ data: Data) -> [AIStreamEvent] {
        buffer.append(data)
        var events: [AIStreamEvent] = []
        while let newline = buffer.firstIndex(of: 0x0A) {
            let line = Data(buffer[buffer.startIndex..<newline])
            buffer.removeSubrange(buffer.startIndex...newline)
            events += decode(line)
        }
        return events
    }

    func finish() -> [AIStreamEvent] {
        var events = buffer.isEmpty ? [] : decode(buffer)
        buffer.removeAll()
        if !ended { events.append(.end(stopReason: nil)) }
        ended = true
        return events
    }

    private func decode(_ line: Data) -> [AIStreamEvent] {
        guard !ended,
              let object = try? JSONSerialization.jsonObject(with: line) as? [String: Any],
              let type = object["type"] as? String else { return [] }
        switch type {
        case "stream_event": return delta(object["event"] as? [String: Any])
        case "result": return result(object)
        default: return []
        }
    }

    private func delta(_ event: [String: Any]?) -> [AIStreamEvent] {
        guard let event, event["type"] as? String == "content_block_delta",
              let delta = event["delta"] as? [String: Any] else { return [] }
        switch delta["type"] as? String {
        case "text_delta":
            guard let text = delta["text"] as? String, !text.isEmpty else { return [] }
            streamedText = true
            return [.textDelta(text)]
        case "thinking_delta":
            guard let thinking = delta["thinking"] as? String, !thinking.isEmpty else { return [] }
            return [.thinkingDelta(thinking)]
        default:
            return []
        }
    }

    private func result(_ object: [String: Any]) -> [AIStreamEvent] {
        ended = true
        var events: [AIStreamEvent] = []
        if object["is_error"] as? Bool == true, !streamedText,
           let message = object["result"] as? String, !message.isEmpty {
            events.append(.textDelta(message))
        }
        if let usage = object["usage"] as? [String: Any] {
            events.append(.usage(AIUsage(
                inputTokens: usage["input_tokens"] as? Int ?? 0,
                outputTokens: usage["output_tokens"] as? Int ?? 0,
                cacheReadTokens: usage["cache_read_input_tokens"] as? Int ?? 0,
                cacheWriteTokens: usage["cache_creation_input_tokens"] as? Int ?? 0)))
        }
        events.append(.end(stopReason: object["stop_reason"] as? String))
        return events
    }
}
