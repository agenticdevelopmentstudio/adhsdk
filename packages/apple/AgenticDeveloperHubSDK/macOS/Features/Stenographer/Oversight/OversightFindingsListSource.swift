import Foundation
import AgenticDeveloperHubSDKCore

/// Backs the AI Oversight window: fetches the observers' findings from the daemon. The
/// row → cell mapping is a pure static function so it is unit-tested without the
/// daemon. Read-only — this window observes; it does not act (yet).
@MainActor
final class OversightFindingsListSource {
    private(set) var rows: [OversightFindingDTO] = []
    /// Set when the last reload could not read the daemon (it is absent or did
    /// not answer); nil once a reload reads it. While it is set the window says
    /// "Daemon unreachable" rather than "No findings".
    private(set) var loadError: StenographerDaemonUnreachable?
    private let service: any StenographerDaemonService

    init(service: any StenographerDaemonService) { self.service = service }

    func reload() async {
        // All statuses, ordered by severity (the daemon's default) so the most
        // urgent lead and resolved/stale history stays visible below them. An
        // unreachable daemon keeps the rows already read and is reported
        // rather than read as no findings.
        guard let fetched = await service.oversightFindings() else {
            loadError = StenographerDaemonUnreachable()
            return
        }
        loadError = nil
        rows = fetched
    }

    /// The header's count line: the unreachable error while the daemon cannot
    /// be read, otherwise how many findings are shown. Pure.
    nonisolated static func countText(shown count: Int, loadError: StenographerDaemonUnreachable?) -> String {
        if let loadError { return loadError.errorDescription ?? StenographerDaemonUnreachable.message }
        return count == 0 ? "No findings" : "\(count) finding(s)"
    }

    /// Display cells for one finding. Pure — unit-tested directly.
    nonisolated static func cells(
        for dto: OversightFindingDTO
    ) -> (session: String, observer: String, kind: String, severity: String, status: String, reason: String) {
        let session = dto.sessionId.isEmpty ? "—" : String(dto.sessionId.prefix(8))
        let observer = dto.observer.isEmpty ? "—" : dto.observer
        let kind = dto.kind.isEmpty ? "—" : dto.kind
        let severity = "\(dto.severity)"
        let status = dto.status.isEmpty ? "—" : dto.status
        let reason = dto.reason.isEmpty ? "—" : dto.reason
        return (session, observer, kind, severity, status, reason)
    }
}
