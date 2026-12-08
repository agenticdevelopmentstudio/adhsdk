import XCTest
@testable import AgenticDeveloperHubSDKNotifications

/// `cookbook/notifications/notice-routing-rules` conformance vectors
/// `rules-override-001` through `rules-override-007`, plus the stack offset's
/// coding now that it lives here.
final class NoticeDisplayOverrideTests: XCTestCase {

    private let alertSet = NoticeStyleSet(
        items: [NoticeProfile(style: .alert, position: .center, layer: .floating)], autoDismiss: 3
    )

    private func encodedString(_ value: some Encodable) throws -> String {
        try XCTUnwrap(String(bytes: try NoticeCoding.encoder.encode(value), encoding: .utf8))
    }

    private func decodeOverride(_ json: String) throws -> NoticeDisplayOverride {
        try NoticeCoding.decoder.decode(NoticeDisplayOverride.self, from: Data(json.utf8))
    }

    private func decodeNotice(_ json: String) throws -> Notice {
        try NoticeCoding.decoder.decode(Notice.self, from: Data(json.utf8))
    }

    // MARK: Coding

    /// rules-override-001
    func testEncodesStyleAsBareUrgencyHideAsStringAndItemsAsObject() throws {
        XCTAssertEqual(try encodedString(NoticeDisplayOverride.style(.now)), #""now""#)
        XCTAssertEqual(try encodedString(NoticeDisplayOverride.hide), #""hide""#)
        let items = try encodedString(NoticeDisplayOverride.items(alertSet))
        XCTAssertEqual(items, #"{"items":\#(try encodedString(alertSet))}"#)
    }

    func testRoundTripsEveryCase() throws {
        for value in [NoticeDisplayOverride.style(.soon), .hide, .items(alertSet)] {
            let data = try NoticeCoding.encoder.encode(value)
            XCTAssertEqual(try NoticeCoding.decoder.decode(NoticeDisplayOverride.self, from: data), value)
        }
    }

    /// rules-override-002
    func testDecodesStyleObject() throws {
        XCTAssertEqual(try decodeOverride(#"{"style":"soon"}"#), .style(.soon))
    }

    func testDecodesBareStrings() throws {
        XCTAssertEqual(try decodeOverride(#""emergency""#), .style(.emergency))
        XCTAssertEqual(try decodeOverride(#""hide""#), .hide)
    }

    func testRejectsUnknownShapes() {
        XCTAssertThrowsError(try decodeOverride(#""loud""#))
        XCTAssertThrowsError(try decodeOverride("42"))
        XCTAssertThrowsError(try decodeOverride(#"{"style":"loud"}"#))
        XCTAssertThrowsError(try decodeOverride(#"{"other":1}"#))
    }

    // MARK: On Notice

    /// rules-override-003
    func testNoticeDecodesUnknownOverrideAsNil() throws {
        let notice = try decodeNotice(#"{"source":"ci","title":"t","displayOverride":42}"#)
        XCTAssertNil(notice.displayOverride)
        let unknown = try decodeNotice(#"{"source":"ci","title":"t","displayOverride":"loud"}"#)
        XCTAssertNil(unknown.displayOverride)
    }

    func testNoticeDecodesOverride() throws {
        let notice = try decodeNotice(#"{"source":"ci","title":"t","displayOverride":"hide"}"#)
        XCTAssertEqual(notice.displayOverride, .hide)
    }

    func testNoticeOmitsNilOverrideAndRoundTripsASetOne() throws {
        let plain = Notice(source: "ci", title: "t")
        XCTAssertFalse(try encodedString(plain).contains("displayOverride"))

        // A whole-second timestamp, as the other round trips use: the wire's
        // ISO-8601 dates carry no fraction, so a `Date()` default never compares equal.
        let styled = Notice(
            timestamp: Date(timeIntervalSince1970: 1_757_000_000), source: "ci", title: "t",
            displayOverride: .items(alertSet))
        let data = try NoticeCoding.encoder.encode(styled)
        XCTAssertEqual(try NoticeCoding.decoder.decode(Notice.self, from: data), styled)
    }

    // MARK: Precedence

    /// rules-override-004
    func testOverrideWinsOverRuleOverrides() {
        var rules = NoticeRoutingRules.defaults
        rules.overrides = [.init(source: "ci", target: .hide)]
        let notice = Notice(source: "ci", title: "t", displayOverride: .style(.emergency))
        XCTAssertEqual(rules.style(for: notice), NoticeRoutingRules.defaultStyle(for: .emergency))
    }

    /// rules-override-005
    func testItemsOverrideAnswersExactlyTheSet() {
        let notice = Notice(source: "ci", title: "t", urgency: .emergency, displayOverride: .items(alertSet))
        XCTAssertEqual(NoticeRoutingRules.defaults.style(for: notice, effectiveUrgency: .emergency), alertSet)
    }

    /// rules-override-006
    func testHideOverrideAnswersTheUrgencySetWithNoItems() {
        let notice = Notice(source: "ci", title: "t", urgency: .now, displayOverride: .hide)
        let style = NoticeRoutingRules.defaults.style(for: notice)
        XCTAssertEqual(style, NoticeRoutingRules.defaultStyle(for: .now).hidden)
        XCTAssertTrue(style.items.isEmpty)
    }

    func testHideOverrideUsesTheEscalatedUrgency() {
        var rules = NoticeRoutingRules.defaults
        var soon = NoticeRoutingRules.defaultStyle(for: .soon)
        soon.snooze = SnoozeSettings(isEnabled: false)
        rules.styles[.soon] = soon
        let notice = Notice(source: "ci", title: "t", urgency: .fyi, displayOverride: .hide)
        XCTAssertEqual(rules.style(for: notice, effectiveUrgency: .soon), soon.hidden)
    }

    func testStyleOverrideIgnoresEscalationAndUsesTheStoredSet() {
        var rules = NoticeRoutingRules.defaults
        rules.styles[.eventually] = alertSet
        let notice = Notice(source: "ci", title: "t", urgency: .fyi, displayOverride: .style(.eventually))
        XCTAssertEqual(rules.style(for: notice, effectiveUrgency: .now), alertSet)
    }

    /// rules-override-007
    func testNoOverrideAnswersTheUrgencySet() {
        let notice = Notice(source: "ci", title: "t", urgency: .soon)
        XCTAssertEqual(NoticeRoutingRules.defaults.style(for: notice), NoticeRoutingRules.defaultStyle(for: .soon))
    }

    // MARK: NoticeStackOffset

    func testStackOffsetCodingIsUnchanged() throws {
        let offset = NoticeStackOffset(dx: 3, dy: -4)
        XCTAssertEqual(try encodedString(offset), #"{"dx":3,"dy":-4}"#)
        let back = try NoticeCoding.decoder.decode(NoticeStackOffset.self, from: Data(#"{"dx":3,"dy":-4}"#.utf8))
        XCTAssertEqual(back, offset)
        XCTAssertTrue(NoticeStackOffset.zero.isZero)
        XCTAssertFalse(offset.isZero)
    }
}
