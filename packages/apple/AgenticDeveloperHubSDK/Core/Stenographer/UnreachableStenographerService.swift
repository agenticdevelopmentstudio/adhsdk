import Foundation

/// A ``StenographerDaemonService`` that reaches no daemon: every read answers
/// nil, every write `false`/nil, and `summarize` throws ``reason``, exactly
/// as ``StenographerHTTPClient`` answers when the daemon is down.
///
/// For a process that must never touch the owner's daemon (an app launched
/// under a test home), so its session panes say "unreachable" rather than
/// reading or changing someone else's sessions.
public struct UnreachableStenographerService: StenographerDaemonService {
    /// Why nothing is reached, thrown by `summarize`.
    public struct Unreachable: LocalizedError, Equatable, Sendable {
        public let reason: String
        public var errorDescription: String? { reason }
    }

    public let reason: String

    public init(reason: String) { self.reason = reason }

    public func health() async -> HealthDTO? { nil }
    public func sessions(
        status: String?, project: String?, sinceHours: Int, includeCounts: Bool
    ) async -> [SessionDTO]? { nil }
    public func session(id: String, includeCounts: Bool) async -> SessionDTO?? { .none }
    public func summarize(sessionId: String) async throws { throw Unreachable(reason: reason) }
    public func conversations(
        limit: Int, includeWorkOutput: Bool, before: String?, sessionId: String?
    ) async -> [ConversationEntryDTO]? { nil }
    public func oversightFindings(status: String?) async -> [OversightFindingDTO]? { nil }
    public func oversightActionTarget(findingId: Int) async -> OversightActionTargetDTO? { nil }
    public func actOnOversightFinding(findingId: Int) async -> OversightActResultDTO? { nil }
    public func oversightScripts() async -> [OversightScript]? { nil }
    public func saveOversightScript(_ script: OversightScript) async -> OversightScript? { nil }
    public func deleteOversightScript(id: String) async -> Bool { false }
    public func resetOversightScript(id: String) async -> OversightScript? { nil }
    public func aiInteractions(limit: Int) async -> [AIInteractionDTO]? { nil }
    public func aiInteraction(id: Int) async -> AIInteractionDTO? { nil }
    public func aiProviderConfigs() async -> [DaemonProviderConfig]? { nil }
    public func summaryPreferences() async -> SummaryPreferenceResponse? { nil }
    public func summaryPreferences(feature: SummaryFeature) async -> SummaryPreferenceResponse? { nil }
    public func oversightPreferences() async -> OversightPreferenceResponse? { nil }
    public func setSummaryPreferences(_ request: SummaryPreferenceRequest) async -> Bool { false }
    public func setOversightPreferences(_ request: OversightPreferenceRequest) async -> Bool { false }
    public func setAIPreferences(_ sync: AIProviderConfigSync) async -> Bool { false }
    public func onReconnect(_ handler: @escaping @Sendable () -> Void) {}
}
