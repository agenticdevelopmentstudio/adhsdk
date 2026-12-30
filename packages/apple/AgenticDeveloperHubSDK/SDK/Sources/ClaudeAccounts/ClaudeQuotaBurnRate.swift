import Foundation

/// How fast a quota window is being spent: the share of the quota used divided
/// by the share of the window elapsed. 1.0 uses the quota up exactly at the
/// reset, 2.0 halfway there.
public enum ClaudeQuotaBurnRate {

    /// The share of a window that must have elapsed before it has a rate. Any
    /// sooner, one prompt over a sliver of the window reads as a wild pace.
    /// 1% is 3 minutes into a 5-hour window and 1h 41m into a 7-day one.
    public static let minimumElapsedShare = 0.01
    public static let fiveHourWindowSeconds = 5 * 3_600
    public static let sevenDayWindowSeconds = 7 * 86_400

    /// The burn rate at `now` (epoch seconds) of a window `windowSeconds` wide
    /// that resets at `resetsAt` with `pct` percent used, or nil when there is
    /// none to give: no percentage or reset, less than
    /// ``minimumElapsedShare`` elapsed, or a reset already past.
    ///
    /// Floating point throughout, so an absurd reset is no rate, not a trap.
    public static func rate(pct: Double?, resetsAt: Int?, windowSeconds: Int, now: Double) -> Double? {
        guard let pct, pct.isFinite, let resetsAt, windowSeconds > 0 else { return nil }
        let width = Double(windowSeconds)
        let elapsed = (width - (Double(resetsAt) - now)) / width
        guard elapsed >= minimumElapsedShare, elapsed <= 1 else { return nil }
        let rate = max(pct, 0) / 100 / elapsed
        return rate.isFinite ? rate : nil
    }
}
