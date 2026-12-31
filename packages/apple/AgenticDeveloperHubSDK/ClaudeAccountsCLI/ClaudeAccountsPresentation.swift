import AgenticDeveloperHubSDK
import AgenticDeveloperHubSDKClaudeAccounts
import Foundation

/// One saved credential the account command can address: an account name and which
/// of its credentials. Built from the daemon's `usage` rows or the app's
/// `saved` listing, whichever the command already has.
public struct ClaudeCredentialRef: Equatable, Sendable {
    public let account: String
    /// `ClaudeCredentialKind`'s raw value, or nil when the pusher never named it.
    public let credentialKind: String?
    public let itemKey: String

    public init(account: String, credentialKind: String?, itemKey: String? = nil) {
        self.account = account
        self.credentialKind = credentialKind
        self.itemKey = itemKey ?? ClaudeCredentialKind.key(account: account, kindRawValue: credentialKind)
    }

    public var kindTitle: String {
        credentialKind.flatMap(ClaudeCredentialKind.init(rawValue:))?.title ?? (credentialKind ?? "—")
    }
}

/// Name resolution and table rendering — everything in the account command that is
/// arithmetic on answers already in hand, kept apart from the I/O so it tests
/// without a daemon.
public enum ClaudeAccountsPresentation {

    /// The credential a typed name means.
    ///
    /// An exact account name wins; otherwise a case-insensitive substring that
    /// only one account contains, so `use work` finds
    /// `me@work.example`. When the account has both kinds saved, `kind` picks
    /// one, and without it the setup token wins: it never rotates under the
    /// terminal that pinned it.
    public static func resolve(
        _ typed: String, among refs: [ClaudeCredentialRef], kind: ClaudeCredentialKind? = nil
    ) -> Result<ClaudeCredentialRef, ClaudeAccountsTransportError> {
        let accounts = orderedUnique(refs.map(\.account))
        let account: String
        if accounts.contains(typed) {
            account = typed
        } else {
            let hits = accounts.filter { $0.localizedCaseInsensitiveContains(typed) }
            switch hits.count {
            case 1: account = hits[0]
            case 0: return .failure(.refused("No saved account matches \"\(typed)\"."))
            default:
                return .failure(.refused(
                    "\"\(typed)\" matches \(hits.count) accounts: \(hits.joined(separator: ", ")). Be more specific."))
            }
        }
        let candidates = refs.filter { $0.account == account }
        if let kind {
            guard let hit = candidates.first(where: { $0.credentialKind == kind.rawValue }) else {
                return .failure(.refused("\(account) has no \(kind.title.lowercased()) credential saved."))
            }
            return .success(hit)
        }
        let preferred = candidates.first { $0.credentialKind == ClaudeCredentialKind.longLived.rawValue }
        return .success(preferred ?? candidates[0])
    }

    public static func refs(from accounts: ClaudeAccountsWire.ClaudeAccountsDTO) -> [ClaudeCredentialRef] {
        accounts.tokens.map {
            ClaudeCredentialRef(account: $0.account, credentialKind: $0.credentialKind, itemKey: $0.itemKey)
        }
    }

    public static func refs(from saved: [ClaudeAccountsWire.ClaudeSavedAccountSummaryDTO]) -> [ClaudeCredentialRef] {
        saved.map { ClaudeCredentialRef(account: $0.name, credentialKind: $0.credentialKind, itemKey: $0.itemKey) }
    }

    // MARK: - usage

    /// The usage table: one row per saved credential, its quota beside its
    /// token state. 👈 marks this terminal's account, 🔑 the machine-wide login.
    static func usageTable(
        _ accounts: ClaudeAccountsWire.ClaudeAccountsDTO, terminalAccount: String, machineLogin: String, now: Date,
        program: ClaudeCommandProgram
    ) -> String {
        guard !accounts.tokens.isEmpty else {
            return "No saved accounts. Save one with `\(program.invocation("save <name>"))` or "
                + "`\(program.invocation("save-login"))`.\n"
        }
        var lines = [
            "   " + padRight("ACCOUNT", 34) + padRight("KIND", 11) + padRight("5-HOUR", 17)
                + padRight("7-DAY", 17) + "TOKEN"
        ]
        for status in accounts.tokens {
            let quota = accounts.quotas.first {
                $0.account == status.account && ($0.credentialKind == nil || $0.credentialKind == status.credentialKind)
            }
            let ref = ClaudeCredentialRef(account: status.account, credentialKind: status.credentialKind)
            let fiveHour = window(quota?.fiveHourPct, quota?.fiveHourResetsAt, error: quota?.errorText, now: now)
            lines.append(
                marker(account: status.account, kind: status.credentialKind,
                       terminalAccount: terminalAccount, machineLogin: machineLogin)
                    + padRight(status.account, 34) + padRight(ref.kindTitle, 11)
                    + padRight(fiveHour, 17)
                    + padRight(window(quota?.sevenDayPct, quota?.sevenDayResetsAt, error: nil, now: now), 17)
                    + tokenState(status.counting(from: now)))
        }
        if let measured = accounts.measuredAt {
            let age = now.timeIntervalSince1970 - measured
            lines.append("\nMeasured \(formatDuration(max(0, age))) ago.")
        }
        return lines.joined(separator: "\n") + "\n"
    }

    // MARK: - list

    /// `showsUnattended` adds a column for the mark, apart from the leading
    /// marker, so a row can show both.
    static func savedTable(
        _ saved: [ClaudeAccountsWire.ClaudeSavedAccountSummaryDTO], terminalAccount: String, machineLogin: String,
        now: Date, showsUnattended: Bool
    ) -> String {
        guard !saved.isEmpty else { return "No saved accounts.\n" }
        func mark(_ text: String) -> String { showsUnattended ? padRight(text, 12) : "" }
        var lines = [
            "   " + padRight("ACCOUNT", 34) + padRight("KIND", 11) + padRight("KEYCHAIN", 10) + mark("UNATTENDED")
                + "SAVED"
        ]
        for entry in saved {
            let ref = ClaudeCredentialRef(account: entry.name, credentialKind: entry.credentialKind)
            let added = entry.addedAt.map { "\(formatDuration(max(0, now.timeIntervalSince1970 - $0))) ago" } ?? "—"
            lines.append(
                marker(account: entry.name, kind: entry.credentialKind,
                       terminalAccount: terminalAccount, machineLogin: machineLogin)
                    + padRight(entry.name, 34) + padRight(ref.kindTitle, 11) + padRight(entry.location, 10)
                    + mark(entry.unattended ? "✓" : "") + added)
        }
        return lines.joined(separator: "\n") + "\n"
    }

    // MARK: - Pieces

    static func marker(account: String, kind: String?, terminalAccount: String, machineLogin: String) -> String {
        if !terminalAccount.isEmpty, account == terminalAccount { return "👈 " }
        if terminalAccount.isEmpty, !machineLogin.isEmpty, account == machineLogin,
           kind == nil || kind == ClaudeCredentialKind.oauth.rawValue {
            return "🔑 "
        }
        return "   "
    }

    static func window(_ pct: Double?, _ resetsAt: Int?, error: String?, now: Date) -> String {
        guard let pct else { return error == nil ? "—" : "error" }
        let used = "\(wholeNumber(pct.rounded()))%"
        guard let resetsAt else { return used }
        let left = Double(resetsAt) - now.timeIntervalSince1970
        return left > 0 ? "\(used) ↻\(compact(left))" : used
    }

    static func tokenState(_ status: ClaudeAccountsWire.ClaudeAccountTokenStatusDTO) -> String {
        switch status.tokenState {
        case .usable, .refreshed:
            guard let left = status.secondsRemaining else { return "ok" }
            return left > 0 ? "ok, \(compact(left)) left" : "expired"
        case .unknown:
            guard let left = status.secondsRemaining else { return "ok (no expiry)" }
            // Known, and not judged: a login left to Claude Code, which refreshes it.
            return left > 0 ? "ok, \(compact(left)) left" : "expired, Claude Code refreshes it"
        default:
            return status.state.replacingOccurrences(of: "_", with: " ")
                + (status.detail.map { " — \($0)" } ?? "")
        }
    }

    /// `3d4h`, `2h10m`, `45m` — narrow enough for a table cell.
    static func compact(_ seconds: Double) -> String {
        let total = wholeNumber(seconds)
        let days = total / 86_400, hours = (total % 86_400) / 3600, minutes = (total % 3600) / 60
        if days > 0 { return "\(days)d\(hours)h" }
        if hours > 0 { return "\(hours)h\(minutes)m" }
        return "\(max(minutes, 1))m"
    }

    private static func orderedUnique(_ names: [String]) -> [String] {
        var seen = Set<String>()
        return names.filter { seen.insert($0).inserted }
    }
}
