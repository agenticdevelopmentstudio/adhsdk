@testable import AgenticDeveloperHubSDKCore
import XCTest

/// `reading-burn-rate`: a quota reading carries each window's burn rate,
/// computed when it is made, and leaves the key out when there is none.
final class AccountQuotaReadingBurnRateTests: XCTestCase {

    private let now = Date(timeIntervalSince1970: 1_800_000_000)
    private let prefix = "anthropic-ratelimit-unified-"

    private func reading(_ fields: [String: String]) -> Sessions.AccountQuotaReadingDTO {
        Sessions.AccountQuotaReadingDTO(
            account: "a",
            headers: Dictionary(uniqueKeysWithValues: fields.map { (prefix + $0.key, $0.value) }), now: now)
    }

    func testEachWindowsRateIsItsOwnAndAMissingOneIsAMissingKey() throws {
        let reading = reading([
            "5h-utilization": "0.5", "5h-reset": "1800009000", "7d-utilization": "0.3"
        ])
        XCTAssertEqual(try XCTUnwrap(reading.fiveHourBurnRate), 1.0, accuracy: 1e-9)
        XCTAssertNil(reading.sevenDayBurnRate, "no reset, no rate")
        let encoded = try JSONSerialization.jsonObject(with: StenographerWire.encoder().encode(reading))
        let json = try XCTUnwrap(encoded as? [String: Any])
        XCTAssertEqual(try XCTUnwrap(json["five_hour_burn_rate"] as? Double), 1.0, accuracy: 1e-9)
        XCTAssertFalse(json.keys.contains("seven_day_burn_rate"))
    }

    func testTheSevenDayRateUsesTheSevenDayWidth() throws {
        let reading = reading(["7d-utilization": "0.5", "7d-reset": "1800302400"])
        XCTAssertEqual(try XCTUnwrap(reading.sevenDayBurnRate), 1.0, accuracy: 1e-9)
        XCTAssertNil(reading.fiveHourBurnRate)
    }

    func testNothingUsedIsAZeroRateAndOverQuotaIsNotCapped() throws {
        XCTAssertEqual(reading(["5h-utilization": "0", "5h-reset": "1800009000"]).fiveHourBurnRate, 0)
        let over = reading(["5h-utilization": "1.05", "5h-reset": "1800009000"])
        XCTAssertEqual(try XCTUnwrap(over.fiveHourBurnRate), 2.1, accuracy: 1e-9)
    }

    func testAReadingWithAnErrorHasNeitherRate() {
        let empty = reading([:])
        XCTAssertNotNil(empty.errorText)
        XCTAssertNil(empty.fiveHourBurnRate)
        let failed = Sessions.AccountQuotaReadingDTO(
            account: "a", fiveHourBurnRate: 1, sevenDayBurnRate: 2, errorText: "offline")
        XCTAssertNil(failed.fiveHourBurnRate)
        XCTAssertNil(failed.sevenDayBurnRate)
    }

    func testANonFiniteRateIsDropped() {
        let reading = Sessions.AccountQuotaReadingDTO(
            account: "a", fiveHourBurnRate: .infinity, sevenDayBurnRate: .nan)
        XCTAssertNil(reading.fiveHourBurnRate)
        XCTAssertNil(reading.sevenDayBurnRate)
    }

    func testAnOlderPayloadWithoutTheRatesDecodes() throws {
        let old = Data(#"{"account":"a","five_hour_pct":42}"#.utf8)
        let reading = try StenographerWire.decoder().decode(Sessions.AccountQuotaReadingDTO.self, from: old)
        XCTAssertEqual(reading.fiveHourPct, 42)
        XCTAssertNil(reading.fiveHourBurnRate)
        XCTAssertNil(reading.sevenDayBurnRate)
    }

    func testAnUnusableResetGivesNoRateAndStillEncodes() throws {
        for reset in ["inf", "1e300", "nan", "soon"] {
            let reading = reading(["5h-utilization": "0.5", "5h-reset": reset])
            XCTAssertEqual(try XCTUnwrap(reading.fiveHourPct), 50, accuracy: 1e-9)
            XCTAssertNil(reading.fiveHourBurnRate, reset)
            XCTAssertNoThrow(try StenographerWire.encoder().encode(reading))
        }
        let milliseconds = reading(["5h-utilization": "0.5", "5h-reset": "1800009000000"])
        XCTAssertEqual(try XCTUnwrap(milliseconds.fiveHourBurnRate), 1.0, accuracy: 1e-9)
    }
}
