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
