import XCTest
import AgenticDeveloperHubSDKDatabase
@testable import AgenticDeveloperHubSDKMacOS

/// The Downloads window's date headings (contract adbrowser-downloads 2.3):
/// `Today`, `Yesterday`, then the full date, newest day first and newest
/// entry first under each.
final class BrowserDownloadsGroupingTests: XCTestCase {

    private var calendar: Calendar = {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(identifier: "America/Los_Angeles")!
        return calendar
    }()
    private let english = Locale(identifier: "en_US")

    /// Noon on December 13, 2026, Pacific.
    private var now: Date { date(2026, 12, 13, 12) }

    private func date(_ year: Int, _ month: Int, _ day: Int, _ hour: Int, _ minute: Int = 0) -> Date {
        calendar.date(from: DateComponents(year: year, month: month, day: day, hour: hour, minute: minute))!
    }

    private func entry(_ name: String, at date: Date) -> BrowserDownloadEntry {
        BrowserDownloadEntry(fileName: name, sourceURL: nil, startedAt: date, state: .finished)
    }

    private func sections(_ entries: [BrowserDownloadEntry]) -> [BrowserDownloadsSection] {
        BrowserDownloadsGrouping.sections(for: entries, now: now, calendar: calendar, locale: english)
    }

    // 2.3.1–2.3.4
    func testTodayYesterdayAndAnEarlierDayAreThreeHeadingsInThatOrder() {
        let result = sections([
            entry("old.zip", at: date(2026, 12, 7, 9)),
            entry("today.zip", at: date(2026, 12, 13, 8)),
            entry("yesterday.zip", at: date(2026, 12, 12, 23))
        ])
        XCTAssertEqual(result.map(\.title), ["Today", "Yesterday", "December 7, 2026"])
        XCTAssertEqual(result.map { $0.entries.map(\.fileName) }, [["today.zip"], ["yesterday.zip"], ["old.zip"]])
    }

    // 2.3.5
    func testSeveralEarlierDaysEachGetAHeadingNewestFirst() {
        let result = sections([
            entry("a", at: date(2026, 11, 30, 10)),
            entry("b", at: date(2026, 12, 7, 10)),
            entry("c", at: date(2026, 12, 1, 10))
        ])
        XCTAssertEqual(result.map(\.title), ["December 7, 2026", "December 1, 2026", "November 30, 2026"])
    }

    // 2.3.6
    func testNewerEntriesComeFirstWithinAHeading() {
        let result = sections([
            entry("morning", at: date(2026, 12, 13, 8)),
            entry("noon", at: date(2026, 12, 13, 11, 59)),
            entry("dawn", at: date(2026, 12, 13, 5))
        ])
        XCTAssertEqual(result.count, 1)
        XCTAssertEqual(result[0].entries.map(\.fileName), ["noon", "morning", "dawn"])
    }

    // 2.3.7
    func testADayWithNoEntriesHasNoHeading() {
        let result = sections([entry("old", at: date(2026, 12, 1, 10))])
        XCTAssertEqual(result.map(\.title), ["December 1, 2026"])
    }

    // 2.3.8
    func testNoEntriesNoHeadings() {
        XCTAssertTrue(sections([]).isEmpty)
    }

    // 2.3.9: the local calendar day, either side of midnight.
    func testEntriesEitherSideOfMidnightFallOnTheirOwnLocalDays() {
        let result = sections([
            entry("before", at: date(2026, 12, 12, 23, 59)),
            entry("after", at: date(2026, 12, 13, 0, 1))
        ])
        XCTAssertEqual(result.map(\.title), ["Today", "Yesterday"])
        XCTAssertEqual(result[0].entries.map(\.fileName), ["after"])
        XCTAssertEqual(result[1].entries.map(\.fileName), ["before"])
    }
}
