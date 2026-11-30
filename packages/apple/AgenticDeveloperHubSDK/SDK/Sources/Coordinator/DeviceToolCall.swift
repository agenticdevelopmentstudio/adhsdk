import Foundation

/// Supplies the bearer token the persona chat attaches to every request.
/// Declared here, not imported, so the core target stays Foundation-only; the
/// HubAuth target adapts a `CredentialProvider` to it.
public protocol PersonaChatCredentials: Sendable {
    /// The token for the next request, or `nil` to send the request unauthenticated.
    func bearerToken() async -> String?
}

/// A request from the persona to run a tool on this device. adh streams it as
/// the `device_tool_call` event and waits for the result before continuing.
///
/// The wire is camelCase today (`callId`, `requiresApproval`) though the /v1
/// documentation says snake_case, so both spellings decode.
public struct DeviceToolCall: Sendable, Equatable, Decodable {
    public let callID: String
    public let name: String
    /// The arguments as the JSON text the persona produced.
    public let arguments: String
    public let requiresApproval: Bool

    public init(callID: String, name: String, arguments: String, requiresApproval: Bool) {
        self.callID = callID
        self.name = name
        self.arguments = arguments
        self.requiresApproval = requiresApproval
    }

    private enum CodingKeys: String, CodingKey {
        case callId, call_id, name, arguments, requiresApproval, requires_approval
    }

    public init(from decoder: any Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        guard let id = try container.decodeIfPresent(String.self, forKey: .callId)
            ?? container.decodeIfPresent(String.self, forKey: .call_id)
        else {
            throw DecodingError.keyNotFound(
                CodingKeys.callId,
                .init(codingPath: decoder.codingPath, debugDescription: "Missing call id.")
            )
        }
        self.callID = id
        self.name = try container.decode(String.self, forKey: .name)
        self.arguments = try container.decodeIfPresent(String.self, forKey: .arguments) ?? ""
        self.requiresApproval = try container.decodeIfPresent(Bool.self, forKey: .requiresApproval)
            ?? container.decodeIfPresent(Bool.self, forKey: .requires_approval)
            ?? false
    }
}

/// What the device reports back for a `DeviceToolCall`.
public struct DeviceToolResult: Sendable, Equatable {
    public let ok: Bool
    /// The result payload, on success: any JSON value, encoded as data.
    public let dataJSON: Data?
    /// A message the persona can read, on failure. adh accepts at most 4000 characters.
    public let error: String?
    /// A short machine-readable reason, on failure. adh accepts at most 64 characters.
    public let code: String?

    public init(ok: Bool, dataJSON: Data? = nil, error: String? = nil, code: String? = nil) {
        self.ok = ok
        self.dataJSON = dataJSON
        self.error = error
        self.code = code
    }

    /// A successful result. `json` is any JSON value already encoded as data.
    public static func success(json: Data? = nil) -> DeviceToolResult {
        DeviceToolResult(ok: true, dataJSON: json)
    }

    public static func failure(error: String, code: String? = nil) -> DeviceToolResult {
        DeviceToolResult(ok: false, error: error, code: code)
    }
}

/// Runs a device tool. Called off the stream's read loop, so a slow tool (or
/// one waiting on the user's approval) does not stall the reply.
public typealias DeviceToolHandler = @Sendable (DeviceToolCall) async -> DeviceToolResult

/// A request from the persona's coordinator to run one `delegate` task on this
/// device, for a role whose model runs here. adh streams it as the
/// `device_delegate` event and waits for the answer before continuing.
///
/// `task` is the whole user message for the role: the coordinator's task,
/// then its context under its own heading. Both spellings decode, as for
/// `DeviceToolCall`. Only the call id and provider kind are required; a
/// missing, null or non-string `role`, `model` or `task` decodes as empty,
/// so the call is still answered.
public struct DeviceDelegateCall: Sendable, Equatable, Decodable {
    public let callID: String
    public let role: String
    /// The provider kind whose key this device runs the role with: `openai`,
    /// `anthropic` or `gemini`.
    public let providerKind: String
    public let model: String
    public let task: String

    public init(callID: String, role: String, providerKind: String, model: String, task: String) {
        self.callID = callID
        self.role = role
        self.providerKind = providerKind
        self.model = model
        self.task = task
    }

    private enum CodingKeys: String, CodingKey {
        case callId, call_id, role, providerKind, provider_kind, model, task
    }

    public init(from decoder: any Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        guard let id = try container.decodeIfPresent(String.self, forKey: .callId)
            ?? container.decodeIfPresent(String.self, forKey: .call_id)
        else {
            throw DecodingError.keyNotFound(
                CodingKeys.callId,
                .init(codingPath: decoder.codingPath, debugDescription: "Missing call id.")
            )
        }
        self.callID = id
        // Only the call id and provider kind are required: with a call id
        // there is a call to answer, so a missing, null or non-string role,
        // model or task reads as empty rather than dropping the call.
        func text(_ key: CodingKeys) -> String {
            ((try? container.decodeIfPresent(String.self, forKey: key)) ?? nil) ?? ""
        }
        self.role = text(.role)
        guard let kind = try container.decodeIfPresent(String.self, forKey: .providerKind)
            ?? container.decodeIfPresent(String.self, forKey: .provider_kind)
        else {
            throw DecodingError.keyNotFound(
                CodingKeys.providerKind,
                .init(codingPath: decoder.codingPath, debugDescription: "Missing provider kind.")
            )
        }
        self.providerKind = kind
        self.model = text(.model)
        self.task = text(.task)
    }
}

/// One model call the device made for a delegation, as adh's device usage
/// entry takes it. adh records it as a cost line paid by the device.
public struct DeviceUsageEntry: Sendable, Equatable {
    /// The role it was spent for; adh fills in the delegation's role when nil.
    public let role: String?
    public let providerKind: String
    public let model: String
    public let inputTokens: Int
    public let outputTokens: Int
    public let cacheReadTokens: Int?
    public let cacheWriteTokens: Int?
    public let reasoningTokens: Int?
    /// True when the call ended early and the counts cover only part of it.
    public let partial: Bool?

    public init(
        role: String? = nil,
        providerKind: String,
        model: String,
        inputTokens: Int,
        outputTokens: Int,
        cacheReadTokens: Int? = nil,
        cacheWriteTokens: Int? = nil,
        reasoningTokens: Int? = nil,
        partial: Bool? = nil
    ) {
        self.role = role
        self.providerKind = providerKind
        self.model = model
        self.inputTokens = inputTokens
        self.outputTokens = outputTokens
        self.cacheReadTokens = cacheReadTokens
        self.cacheWriteTokens = cacheWriteTokens
        self.reasoningTokens = reasoningTokens
        self.partial = partial
    }

    /// The provider kinds adh's `tool_results` schema accepts.
    static let providerKinds: Set<String> = ["openai", "anthropic", "gemini"]
    /// adh's limit on `model`, in UTF-16 code units, after trimming.
    static let maxModelUTF16 = 200
    /// adh's limit on each token count.
    static let maxTokens = 10_000_000

    /// This entry within adh's limits, or nil when it cannot be made valid:
    /// a provider kind adh does not know, or a model that is empty once
    /// trimmed. adh refuses the whole post over one bad entry, answer
    /// included, so counts are clamped to `0...maxTokens`, the model is
    /// trimmed and cut to `maxModelUTF16`, and a role adh would refuse is
    /// dropped, leaving adh to fill in the delegation's role.
    var sanitized: DeviceUsageEntry? {
        guard Self.providerKinds.contains(providerKind) else { return nil }
        let trimmedModel = DeviceToolResultBody.truncated(
            model.trimmingCharacters(in: .whitespacesAndNewlines),
            toUTF16: Self.maxModelUTF16
        ).trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmedModel.isEmpty else { return nil }
        func clamp(_ count: Int) -> Int { min(max(count, 0), Self.maxTokens) }
        return DeviceUsageEntry(
            role: role.flatMap { Self.isValidRole($0) ? $0 : nil },
            providerKind: providerKind,
            model: trimmedModel,
            inputTokens: clamp(inputTokens),
            outputTokens: clamp(outputTokens),
            cacheReadTokens: cacheReadTokens.map(clamp),
            cacheWriteTokens: cacheWriteTokens.map(clamp),
            reasoningTokens: reasoningTokens.map(clamp),
            partial: partial
        )
    }

    /// This entry with `other`'s counts added, each sum clamped to
    /// `maxTokens`. The role, provider kind and model stay this entry's; an
    /// optional count stays nil only when both are nil, and the result is
    /// partial when either is.
    func adding(_ other: DeviceUsageEntry) -> DeviceUsageEntry {
        func sum(_ a: Int, _ b: Int) -> Int { min(a + b, Self.maxTokens) }
        func sumOptional(_ a: Int?, _ b: Int?) -> Int? {
            a == nil && b == nil ? nil : sum(a ?? 0, b ?? 0)
        }
        let eitherPartial: Bool? = (partial == true || other.partial == true)
            ? true
            : (partial ?? other.partial)
        return DeviceUsageEntry(
            role: role,
            providerKind: providerKind,
            model: model,
            inputTokens: sum(inputTokens, other.inputTokens),
            outputTokens: sum(outputTokens, other.outputTokens),
            cacheReadTokens: sumOptional(cacheReadTokens, other.cacheReadTokens),
            cacheWriteTokens: sumOptional(cacheWriteTokens, other.cacheWriteTokens),
            reasoningTokens: sumOptional(reasoningTokens, other.reasoningTokens),
            partial: eitherPartial
        )
    }

    /// Whether adh takes `role`: `^[a-z][a-z0-9_-]{0,31}$`.
    static func isValidRole(_ role: String) -> Bool {
        let scalars = Array(role.unicodeScalars)
        guard (1...32).contains(scalars.count),
              let first = scalars.first, ("a"..."z").contains(first)
        else { return false }
        return scalars.allSatisfy {
            ("a"..."z").contains($0) || ("0"..."9").contains($0) || $0 == "_" || $0 == "-"
        }
    }

    /// The snake_case wire object; the /v1 gateway maps it to adh's names.
    /// It is sent as given, so pass a `sanitized` entry.
    var wireObject: [String: Any] {
        var out: [String: Any] = [
            "provider_kind": providerKind,
            "model": model,
            "input_tokens": inputTokens,
            "output_tokens": outputTokens,
        ]
        if let role { out["role"] = role }
        if let cacheReadTokens { out["cache_read_tokens"] = cacheReadTokens }
        if let cacheWriteTokens { out["cache_write_tokens"] = cacheWriteTokens }
        if let reasoningTokens { out["reasoning_tokens"] = reasoningTokens }
        if let partial { out["partial"] = partial }
        return out
    }
}

/// What the device reports back for a `DeviceDelegateCall`. adh reads a
/// success's data as `{"text": <the role's answer>}`; `answer(text:usage:)`
/// builds exactly that.
public struct DeviceDelegateAnswer: Sendable, Equatable {
    public let result: DeviceToolResult
    /// One entry per model call made; empty sends no `usage`. adh takes at most 32.
    public let usage: [DeviceUsageEntry]

    public init(result: DeviceToolResult, usage: [DeviceUsageEntry] = []) {
        self.result = result
        self.usage = usage
    }

    /// A successful answer carrying the role's text.
    public static func answer(text: String, usage: [DeviceUsageEntry] = []) -> DeviceDelegateAnswer {
        let data = try? JSONSerialization.data(withJSONObject: ["text": text])
        return DeviceDelegateAnswer(result: .success(json: data), usage: usage)
    }

    public static func failure(
        error: String,
        code: String? = nil,
        usage: [DeviceUsageEntry] = []
    ) -> DeviceDelegateAnswer {
        DeviceDelegateAnswer(result: .failure(error: error, code: code), usage: usage)
    }
}

/// Runs a delegated role task on this device. Called off the stream's read
/// loop, like a device tool.
public typealias DeviceDelegateHandler = @Sendable (DeviceDelegateCall) async -> DeviceDelegateAnswer
