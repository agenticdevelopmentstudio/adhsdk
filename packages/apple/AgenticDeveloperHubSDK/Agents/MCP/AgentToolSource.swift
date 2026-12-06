import Foundation
import AgenticDeveloperHubSDKCore

/// Serves a set of `AgentTool`s as a `ChatToolSource`, so `HostMCPServer`
/// exposes them to any MCP client (`serveStdio()`), and a chat engine's tool
/// loop can run them.
///
/// Built from a host (`init(host:)`), every call passes the host's gate with
/// its `external` permission set, as a `POST tools/<name>` does: a `never`
/// tool is refused, an `ask` tool waits for an approval, and a mutation is
/// logged as `external`. Built from tools (`init(tools:)`), it runs them
/// directly, for tools gated elsewhere, such as `RemoteAgentTools`, whose host
/// gates each call.
///
/// ```swift
/// let server = HostMCPServer(appName: "rooster", appVersion: version)
/// await server.register(AgentToolSource(tools: try await RemoteAgentTools(transport: http).load()), prefix: nil)
/// try await server.serveStdio()
/// ```
public struct AgentToolSource: ChatToolSource {

    public let tools: [any AgentTool]
    /// The caller every tool sees (`external` for an MCP client).
    public let caller: String
    /// The host whose gate every call passes, or nil when the tools are run directly.
    private let host: AgentHost?

    /// Runs `tools` directly, with no permission check: for tools whose own
    /// host gates each call (`RemoteAgentTools`).
    public init(tools: [any AgentTool], caller: String = AgentHandlers.defaultToolCaller) {
        self.tools = tools
        self.caller = caller
        self.host = nil
    }

    /// Runs the host's tools through its gate with the `external` permission set.
    public init(host: AgentHost, caller: String = AgentHandlers.defaultToolCaller) {
        self.tools = host.tools
        self.caller = caller
        self.host = host
    }

    public func toolDefinitions() async -> [ToolDefinition] {
        tools.map { tool in
            ToolDefinition(
                name: tool.name, description: tool.description, parametersJSONSchema: Data(tool.inputSchemaJSON.utf8))
        }
    }

    /// Runs the tool, returning its `resultJSON`, or the error's message with
    /// `isError` set (a gate's refusal, denial or approval timeout included).
    /// The MCP caller id is not passed on: a tool sees `caller`.
    public func callTool(
        name: String, argumentsJSON: Data, caller _: String?
    ) async -> (content: String, isError: Bool) {
        guard let tool = tools.first(where: { $0.name == name }) else {
            return (AgentToolError.unknownTool(name).localizedDescription, true)
        }
        let arguments = argumentsJSON.isEmpty ? "{}" : (String(bytes: argumentsJSON, encoding: .utf8) ?? "")
        let context = ToolCallContext(caller: caller)
        do {
            let outcome: ToolOutcome
            if let host {
                outcome = try await host.runTool(
                    name, argumentsJSON: arguments, context: context, permissionSet: AgentHost.externalPermissionSet)
            } else {
                outcome = try await tool.run(argumentsJSON: arguments, context: context)
            }
            return (outcome.resultJSON, false)
        } catch {
            return (error.localizedDescription, true)
        }
    }
}
