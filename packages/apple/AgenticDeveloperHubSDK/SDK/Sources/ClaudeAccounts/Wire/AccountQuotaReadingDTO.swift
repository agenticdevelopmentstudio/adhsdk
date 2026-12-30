import Foundation

extension ClaudeAccountsWire {

    /// One saved account's live quota reading, with the burn rate of each window.
    ///
    /// Two things measure, both with ``ClaudeQuotaProbe``: the daemon, whose
    /// answer the status line, the widget and the HTTP API read, with credentials
    /// the app pushed in as `ClaudeCredentialDTO`; and `claude-accounts usage`, in
    /// its own process.
    ///
    /// Percentages are normalized to 0-100. `errorText` is set (and the quota fields
    /// nil) when the probe for that account failed.
    public struct AccountQuotaReadingDTO: Codable, Sendable {
        public let account: String
        /// Which of the account's credentials this reading measured, as
        /// `ClaudeCredentialKind`'s raw value.
        ///
        /// It is on the wire because the bucket it names is not the account's: a
        /// setup token and the same email's login are metered separately, so two
        /// readings for one address are two different measurements and neither one
        /// may be drawn as the other.
        public let credentialKind: String?
        public let fiveHourPct: Double?
        public let fiveHourResetsAt: Int?
        public let fiveHourStatus: String?
        /// The window's ``ClaudeQuotaBurnRate`` at the instant it was measured, or
        /// nil when it had none. A view that draws a live pace computes its own.
        public let fiveHourBurnRate: Double?
        public let sevenDayPct: Double?
        public let sevenDayResetsAt: Int?
        public let sevenDayStatus: String?
        /// See `fiveHourBurnRate`.
        public let sevenDayBurnRate: Double?
        /// Anthropic's own Fable bucket — the `7d_oi` window
        /// (`seven_day_overage_included`), which Claude Code labels "Fable limit" —
        /// as a percentage (0-100) of what the tier may spend, normalized like the
        /// utilizations beside it.
        ///
        /// Claude Code describes it as a per-model bucket "present only for
        /// accounts whose responses carry that window", and none of the accounts
        /// probed so far do: every one of them answers without it. So this is `nil`
        /// almost always, and the Fable row falls back to stenographer's own
        /// estimate (`DatabaseManager.fablePct`); when a response does carry it,
        /// the gateway's number is the answer and no estimate is made.
        ///
        /// (`fallback-percentage`, which every probe DOES carry, is not this. It is
        /// the model-fallback threshold — it read 0.2 in the wild before Fable
        /// existed, and Claude Code never reads it.)
        public let fableLimitPct: Double?
        /// When the `7d_oi` window resets (unix seconds), or nil with it.
        public let fableLimitResetsAt: Int?
        /// The `7d_oi` window's status — `rejected` once Fable is refused.
        public let fableLimitStatus: String?
        public let errorText: String?

        public init(
            account: String,
            credentialKind: String? = nil,
            fiveHourPct: Double? = nil,
            fiveHourResetsAt: Int? = nil,
            fiveHourStatus: String? = nil,
            fiveHourBurnRate: Double? = nil,
            sevenDayPct: Double? = nil,
            sevenDayResetsAt: Int? = nil,
            sevenDayStatus: String? = nil,
            sevenDayBurnRate: Double? = nil,
            fableLimitPct: Double? = nil,
            fableLimitResetsAt: Int? = nil,
            fableLimitStatus: String? = nil,
            errorText: String? = nil
        ) {
            self.account = account
            self.credentialKind = credentialKind
            self.fiveHourPct = Self.finite(fiveHourPct)
            self.fiveHourResetsAt = fiveHourResetsAt
            self.fiveHourStatus = fiveHourStatus
            // A failed reading measured nothing, so it has no pace either.
            self.fiveHourBurnRate = errorText == nil ? Self.finite(fiveHourBurnRate) : nil
            self.sevenDayPct = Self.finite(sevenDayPct)
            self.sevenDayResetsAt = sevenDayResetsAt
            self.sevenDayStatus = sevenDayStatus
            self.sevenDayBurnRate = errorText == nil ? Self.finite(sevenDayBurnRate) : nil
            self.fableLimitPct = Self.finite(fableLimitPct)
            self.fableLimitResetsAt = fableLimitResetsAt
            self.fableLimitStatus = fableLimitStatus
            self.errorText = errorText
        }

        /// `value` when it is a finite number, else nil. A percentage or rate that is
        /// NaN or infinite is never stored, so it never reaches JSON or the UI.
        static func finite(_ value: Double?) -> Double? {
            guard let value, value.isFinite else { return nil }
            return value
        }

        /// Reads one probe's `anthropic-ratelimit-unified-*` response headers (keys
        /// lowercased).
        ///
        /// Utilization is a 0-1 fraction that can exceed 1.0 once an account is over
        /// quota (verified: header 0.27 == 27%; an over-quota account sends e.g.
        /// 1.05 == 105%), so always multiply by 100. The old
        /// `value <= 1 ? value * 100 : value` heuristic hit the `else` branch for
        /// over-quota fractions and silently truncated them (1.05 rendered "1.0%").
        ///
        /// Lives here, on the type every side shares, because the reading is the
        /// wire shape: whoever probed builds it straight off the response, and the
        /// app decodes the same struct to draw it.
        ///
        /// `now` is the instant of the reading, which its burn rates are computed at.
        public init(account: String, credentialKind: String? = nil, headers: [String: String], now: Date = Date()) {
            func pct(_ prefix: String) -> Double? {
                guard let raw = headers["anthropic-ratelimit-unified-\(prefix)-utilization"],
                      let value = Double(raw) else { return nil }
                // `nan`, `inf` and a value whose percentage overflows parse as
                // Doubles but are no reading at all: the wire coder cannot
                // encode them, and nothing can draw them.
                return Self.finite(value * 100)
            }
            func reset(_ prefix: String) -> Int? {
                guard let raw = headers["anthropic-ratelimit-unified-\(prefix)-reset"],
                      let value = Double(raw) else { return nil }
                // Millisecond epochs (>1e12) normalize to seconds. `inf`, `nan` and
                // out-of-range values parse as Doubles but would trap in `Int(_:)`;
                // they are no reading at all.
                let seconds = (value > 1e12 ? value / 1000 : value).rounded(.towardZero)
                return Int(exactly: seconds)
            }
            func status(_ prefix: String) -> String? { headers["anthropic-ratelimit-unified-\(prefix)-status"] }
            func burnRate(_ prefix: String, windowSeconds: Int) -> Double? {
                ClaudeQuotaBurnRate.rate(
                    pct: pct(prefix), resetsAt: reset(prefix), windowSeconds: windowSeconds,
                    now: now.timeIntervalSince1970)
            }
            self.init(
                account: account,
                credentialKind: credentialKind,
                fiveHourPct: pct("5h"),
                fiveHourResetsAt: reset("5h"),
                fiveHourStatus: status("5h"),
                fiveHourBurnRate: burnRate("5h", windowSeconds: ClaudeQuotaBurnRate.fiveHourWindowSeconds),
                sevenDayPct: pct("7d"),
                sevenDayResetsAt: reset("7d"),
                sevenDayStatus: status("7d"),
                sevenDayBurnRate: burnRate("7d", windowSeconds: ClaudeQuotaBurnRate.sevenDayWindowSeconds),
                fableLimitPct: pct("7d_oi"),
                fableLimitResetsAt: reset("7d_oi"),
                fableLimitStatus: status("7d_oi"),
                // Neither window answered: the call came back, and told us nothing.
                // That is a failed reading, not a reading of zero.
                errorText: pct("5h") == nil && pct("7d") == nil ? "no usage readings in response" : nil)
        }
    }
}
