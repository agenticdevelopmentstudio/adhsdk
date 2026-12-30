import AgenticDeveloperHubSDK
import XCTest

/// ``ClaudeQuotaBurnRate``: the share of quota used over the share of the window
/// elapsed, and when there is no rate to give.
final class ClaudeQuotaBurnRateTests: XCTestCase {

    private let now = 1_800_000_000.0
    private let fiveHours = ClaudeQuotaBurnRate.fiveHourWindowSeconds
    private let week = ClaudeQuotaBurnRate.sevenDayWindowSeconds

    /// The rate of a window that resets `left` seconds from `now`.
    private func rate(_ pct: Double?, left: Int?, width: Int) -> Double? {
        ClaudeQuotaBurnRate.rate(pct: pct, resetsAt: left.map { Int(now) + $0 }, windowSeconds: width, now: now)
    }

    func testTheWindowsAreFiveHoursAndSevenDaysWide() {
        XCTAssertEqual(fiveHours, 18_000)
        XCTAssertEqual(week, 604_800)
    }

    func testHalfUsedAtHalfTheWindowIsOnPace() throws {
        XCTAssertEqual(try XCTUnwrap(rate(50, left: 9_000, width: fiveHours)), 1.0, accuracy: 1e-9)
        XCTAssertEqual(try XCTUnwrap(rate(50, left: 302_400, width: week)), 1.0, accuracy: 1e-9)
    }

    func testThirtyPercentAtATenthOfTheWindowIsThreeTimesThePace() throws {
        XCTAssertEqual(try XCTUnwrap(rate(30, left: 16_200, width: fiveHours)), 3.0, accuracy: 1e-9)
    }

    func testNoRateInsideTheFirstOnePercent() {
        XCTAssertNil(rate(50, left: 17_821, width: fiveHours))
        XCTAssertNil(rate(50, left: 598_753, width: week))
    }

    func testExactlyOnePercentElapsedHasARate() throws {
        XCTAssertEqual(try XCTUnwrap(rate(1, left: 17_820, width: fiveHours)), 1.0, accuracy: 1e-9)
        XCTAssertEqual(try XCTUnwrap(rate(1, left: 598_752, width: week)), 1.0, accuracy: 1e-9)
    }

    func testNoRateOnceTheResetHasPassed() {
        XCTAssertNil(rate(50, left: -1, width: fiveHours))
    }

    func testAResetAtThisVeryInstantHasARate() throws {
        XCTAssertEqual(try XCTUnwrap(rate(80, left: 0, width: fiveHours)), 0.8, accuracy: 1e-9)
    }

    func testNoRateForAResetMoreThanAWindowAway() {
        XCTAssertNil(rate(50, left: 18_001, width: fiveHours))
    }

    func testNoRateWithoutAPercentage() {
        XCTAssertNil(rate(nil, left: 9_000, width: fiveHours))
        XCTAssertNil(rate(.nan, left: 9_000, width: fiveHours))
        XCTAssertNil(rate(.infinity, left: 9_000, width: fiveHours))
    }

    func testNoRateWithoutAReset() {
        XCTAssertNil(rate(50, left: nil, width: fiveHours))
    }

    func testNoRateForAWindowWithNoWidth() {
        XCTAssertNil(rate(50, left: 0, width: 0))
        XCTAssertNil(rate(50, left: 0, width: -1))
    }

    func testNothingUsedIsAZeroRateNotAnAbsentOne() {
        XCTAssertEqual(rate(0, left: 9_000, width: fiveHours), 0.0)
    }

    func testOverQuotaIsNotCapped() throws {
        XCTAssertEqual(try XCTUnwrap(rate(120, left: 9_000, width: fiveHours)), 2.4, accuracy: 1e-9)
    }

    func testANegativePercentageCountsAsNothingUsed() {
        XCTAssertEqual(rate(-5, left: 9_000, width: fiveHours), 0.0)
    }

    func testAnAbsurdResetIsNoRateAndNoTrap() {
        for reset in [Int.max, Int.min] {
            XCTAssertNil(ClaudeQuotaBurnRate.rate(pct: 50, resetsAt: reset, windowSeconds: fiveHours, now: now))
        }
    }

    /// Worked by hand from the Usage window's own formula, which this replaces.
    func testItAgreesWithTheUsageWindowsFormula() throws {
        XCTAssertEqual(try XCTUnwrap(rate(62.5, left: 7_200, width: fiveHours)), 1.0416666667, accuracy: 1e-9)
        XCTAssertEqual(try XCTUnwrap(rate(12, left: 518_400, width: week)), 0.84, accuracy: 1e-9)
        XCTAssertNil(rate(3, left: 604_700, width: week))
    }
}
