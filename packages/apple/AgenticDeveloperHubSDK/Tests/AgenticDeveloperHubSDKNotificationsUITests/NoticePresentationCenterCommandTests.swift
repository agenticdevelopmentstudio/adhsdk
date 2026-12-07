import XCTest
import AgenticDeveloperHubSDKNotifications
@testable import AgenticDeveloperHubSDKNotificationsUI

private struct AlwaysFocused: NoticeFocusMonitor {
    var isFocused: Bool { true }
}

/// `cookbook/notifications-ui/notice-presentation-center` conformance vectors
/// `center-cmd-001` through `center-cmd-010`: the host's `reshow`, `hide`
/// and `restyle` commands and the in-memory hidden ids.
@MainActor
final class NoticePresentationCenterCommandTests: XCTestCase {

    private struct Harness {
        let center: NoticePresentationCenter
        let handler: RecordingHandler
        let toast: RecordingPresenter
        let alert: RecordingPresenter
        let clock: Clock
    }

    private func harness(
        rules: NoticeRoutingRules = .defaults,
        focus: NoticeFocusMonitor = NeverFocused()
    ) -> Harness {
        let handler = RecordingHandler()
        let clock = Clock()
        let center = NoticePresentationCenter(
            handler: handler, rules: { rules }, filter: { NoticeFilter() }, focus: focus,
            idle: IdleMonitor(idleSeconds: { 0 }), clock: { clock.now })
        let toast = RecordingPresenter()
        let alert = RecordingPresenter()
        center.presenters = [.toast: toast, .alert: alert]
        return Harness(center: center, handler: handler, toast: toast, alert: alert, clock: clock)
    }

    private func notice(
        _ id: String,
        source: String = "ci",
        urgency: Notice.Urgency = .soon,
        state: Notice.Lifecycle = .unread,
        displayOverride: NoticeDisplayOverride? = nil,
        key: String? = nil,
        at clock: Clock
    ) -> Notice {
        Notice(id: id, timestamp: clock.now, source: source, title: id, urgency: urgency, key: key, state: state,
               displayOverride: displayOverride)
    }

    // MARK: reshow

    /// center-cmd-001
    func testReshowPresentsAReadNoticeAlreadyEvaluated() {
        var hidden = NoticeRoutingRules.defaults
        hidden.overrides = [.init(source: "quiet", target: .hide)]
        let env = harness(rules: hidden)
        // Evaluated once and drawn nowhere, so receive would never show it again.
        env.center.receive(notice("a", source: "quiet", at: env.clock))
        XCTAssertTrue(env.toast.shownIDs.isEmpty)

        env.center.reshow(notice("a", state: .read, at: env.clock))

        XCTAssertEqual(env.toast.shownIDs, ["a"])
        XCTAssertEqual(env.center.presentedStyles(of: "a"), [.toast])
        XCTAssertTrue(env.handler.calls.isEmpty)
    }

    func testReshowBypassesExpiryAndTheFocusHold() {
        let env = harness(focus: AlwaysFocused())
        var expired = notice("a", at: env.clock)
        expired.expiresAt = env.clock.now.addingTimeInterval(-60)

        env.center.reshow(expired)

        XCTAssertEqual(env.toast.shownIDs, ["a"])
    }

    func testReshowBypassesFloodFolding() {
        var rules = NoticeRoutingRules.defaults
        rules.flood = FloodFolder.Configuration(threshold: 1, window: 60)
        let env = harness(rules: rules)
        env.center.receive(notice("a", at: env.clock))
        env.center.receive(notice("b", at: env.clock))
        XCTAssertEqual(env.toast.shownIDs, ["a", "flood:ci"])

        env.center.reshow(notice("b", at: env.clock))

        XCTAssertTrue(env.toast.shownIDs.contains("b"))
    }

    /// center-cmd-002
    func testReshowOfANoticeOnScreenReplacesIt() {
        let env = harness()
        env.center.receive(notice("a", at: env.clock))

        env.center.reshow(notice("a", at: env.clock))

        XCTAssertEqual(env.toast.shownIDs, ["a"])
        XCTAssertEqual(env.toast.shown.count, 1)
        XCTAssertEqual(env.toast.replaced.map(\.old), ["a"])
    }

    /// center-cmd-010
    func testReshowWithAHiddenStylePresentsNothing() {
        let env = harness()

        env.center.reshow(notice("a", displayOverride: .hide, at: env.clock))

        XCTAssertTrue(env.toast.shown.isEmpty)
        XCTAssertTrue(env.alert.shown.isEmpty)
        XCTAssertEqual(env.center.presentedStyles(of: "a"), [])
    }

    func testAReshownReplacedNoticeIsTakenDownByItsArchive() {
        let env = harness()
        env.center.receive(notice("a", key: "build", at: env.clock))
        env.center.receive(notice("b", key: "build", at: env.clock))

        env.center.reshow(notice("a", key: "build", at: env.clock))
        XCTAssertTrue(env.toast.shownIDs.contains("a"))

        env.center.apply(NoticeStateChange(id: "a", state: .archived, stateAt: env.clock.now))
        XCTAssertFalse(env.toast.shownIDs.contains("a"))
    }

    func testReshowTakesThePlaceOfACardWithTheSameKey() {
        let env = harness()
        env.center.receive(notice("a", key: "build", at: env.clock))
        env.center.receive(notice("b", key: "build", at: env.clock))
        XCTAssertEqual(env.toast.shownIDs, ["b"])

        env.center.reshow(notice("a", key: "build", at: env.clock))

        XCTAssertEqual(env.toast.shownIDs, ["a"])
        XCTAssertEqual(env.toast.replaced.last?.old, "b")
    }

    // MARK: hide

    /// center-cmd-003
    func testHideTakesTheNoticeOffScreenWithoutReportingAChange() {
        let env = harness()
        env.center.receive(notice("a", at: env.clock))

        env.center.hide(id: "a")

        XCTAssertEqual(env.toast.removed, ["a"])
        XCTAssertTrue(env.toast.shownIDs.isEmpty)
        XCTAssertNil(env.center.newestShownID)
        XCTAssertTrue(env.handler.calls.isEmpty)
    }

    /// center-cmd-004
    func testAHiddenNoticeIsSkippedByReceiveAndReconcile() {
        let env = harness()
        let shown = notice("a", at: env.clock)
        env.center.receive(shown)
        env.center.hide(id: "a")

        env.center.receive(shown)
        env.center.reconcile(active: [shown])

        XCTAssertTrue(env.toast.shownIDs.isEmpty)
        XCTAssertEqual(env.toast.shown.count, 1)
    }

    func testHidingAFoldedNoticeLowersItsSummaryCount() {
        var rules = NoticeRoutingRules.defaults
        rules.flood = FloodFolder.Configuration(threshold: 1, window: 60)
        let env = harness(rules: rules)
        env.center.receive(notice("a", at: env.clock))
        env.center.receive(notice("b", at: env.clock))
        env.center.receive(notice("c", at: env.clock))
        XCTAssertEqual(env.toast.notices["flood:ci"]?.title, "3 from ci")

        env.center.hide(id: "c")

        XCTAssertEqual(env.toast.notices["flood:ci"]?.title, "2 from ci")
        XCTAssertEqual(env.toast.shownIDs, ["a", "flood:ci"])

        env.center.receive(notice("d", at: env.clock))
        XCTAssertEqual(env.toast.notices["flood:ci"]?.title, "3 from ci", "the flood counts on from there")
    }

    func testHideRemembersANoticeNotYetOnScreen() {
        let env = harness()

        env.center.hide(id: "a")
        env.center.receive(notice("a", at: env.clock))

        XCTAssertTrue(env.toast.shown.isEmpty)
    }

    /// center-cmd-005
    func testReshowClearsTheHide() {
        let env = harness()
        let shown = notice("a", at: env.clock)
        env.center.receive(shown)
        env.center.hide(id: "a")

        env.center.reshow(shown)
        XCTAssertEqual(env.toast.shownIDs, ["a"])

        env.center.reconcile(active: [shown])
        XCTAssertEqual(env.toast.shownIDs, ["a"])
    }

    /// center-cmd-008
    func testAStateChangeOtherThanUnreadClearsTheHide() {
        let env = harness()
        env.center.hide(id: "a")

        env.center.apply(NoticeStateChange(id: "a", state: .unread, stateAt: env.clock.now))
        env.center.receive(notice("a", at: env.clock))
        XCTAssertTrue(env.toast.shown.isEmpty, "unread is not a departure")

        env.center.apply(NoticeStateChange(id: "a", state: .archived, stateAt: env.clock.now))
        env.center.receive(notice("a", at: env.clock))
        XCTAssertEqual(env.toast.shownIDs, ["a"])
    }

    func testAReconcileThatNoLongerListsTheNoticeClearsTheHide() {
        let env = harness()
        let shown = notice("a", at: env.clock)
        env.center.hide(id: "a")

        env.center.reconcile(active: [shown])
        XCTAssertTrue(env.toast.shown.isEmpty)

        env.center.reconcile(active: [])
        env.center.reconcile(active: [shown])
        XCTAssertEqual(env.toast.shownIDs, ["a"])
    }

    func testAPartialReconcileKeepsTheHideOfANoticeItDoesNotCover() {
        let env = harness()
        let quiet = notice("a", urgency: .fyi, at: env.clock)
        env.center.receive(quiet)
        env.center.hide(id: "a")

        env.center.reconcile(active: [], covering: { $0.urgency != .fyi })
        env.center.receive(quiet)

        XCTAssertTrue(env.toast.shownIDs.isEmpty)
    }

    func testACoveringReconcileThatNoLongerListsAKnownNoticeClearsTheHide() {
        let env = harness()
        let shown = notice("a", at: env.clock)
        env.center.receive(shown)
        env.center.hide(id: "a")

        env.center.reconcile(active: [], covering: { $0.urgency != .fyi })
        env.center.receive(shown)

        XCTAssertEqual(env.toast.shownIDs, ["a"])
    }

    // MARK: restyle

    /// center-cmd-006
    func testRestyleMovesANoticeOnScreenToItsNewStyle() {
        let env = harness()
        env.center.receive(notice("a", at: env.clock))

        env.center.restyle(notice("a", displayOverride: .style(.now), at: env.clock))

        XCTAssertEqual(env.alert.shownIDs, ["a"])
        XCTAssertTrue(env.toast.shownIDs.isEmpty)
        XCTAssertEqual(env.toast.removed, ["a"])
        XCTAssertEqual(env.center.presentedStyles(of: "a"), [.alert])
    }

    func testRestyleToAHiddenStyleTakesTheCardsDown() {
        let env = harness()
        env.center.receive(notice("a", at: env.clock))

        env.center.restyle(notice("a", displayOverride: .hide, at: env.clock))

        XCTAssertTrue(env.toast.shownIDs.isEmpty)
        XCTAssertEqual(env.center.presentedStyles(of: "a"), [])
    }

    /// center-cmd-007
    func testARefreshKeepsTheEscalationTheCardReached() {
        let env = harness()
        env.center.receive(notice("a", at: env.clock))
        env.clock.now.addTimeInterval(901)
        env.center.tick()
        XCTAssertEqual(env.alert.shownIDs, ["a"])

        env.center.reshow(notice("a", at: env.clock))

        XCTAssertEqual(env.alert.shownIDs, ["a"], "still at the escalated set")
        XCTAssertTrue(env.toast.shownIDs.isEmpty, "no drop back to the stored urgency's toast")
        XCTAssertEqual(env.alert.notices["a"]?.urgency, .now)
        env.center.tick()
        XCTAssertEqual(env.alert.shown.count, 1, "not escalated a second time")
    }

    func testANoticeWithAStyleOverrideNeverEscalates() {
        let env = harness()
        env.center.receive(notice("a", displayOverride: .style(.soon), at: env.clock))
        env.clock.now.addTimeInterval(3600)

        env.center.tick()

        XCTAssertEqual(env.toast.shownIDs, ["a"])
        XCTAssertEqual(env.toast.shown.count, 1)
        XCTAssertTrue(env.toast.replaced.isEmpty, "the card is not redrawn")
        XCTAssertTrue(env.alert.shown.isEmpty)
    }

    func testTheFocusHoldWeighsAStyleOverride() {
        let env = harness(focus: AlwaysFocused())

        env.center.receive(notice("raised", urgency: .soon, displayOverride: .style(.now), at: env.clock))
        env.center.receive(notice("lowered", urgency: .now, displayOverride: .style(.fyi), at: env.clock))

        XCTAssertEqual(env.alert.shownIDs, ["raised"], "restyled to Now passes the hold")
        XCTAssertTrue(env.toast.shownIDs.isEmpty, "restyled to FYI is held")
    }

    func testRestyleOfANoticeNotOnScreenDoesNothing() {
        let env = harness()

        env.center.restyle(notice("a", displayOverride: .style(.now), at: env.clock))

        XCTAssertTrue(env.toast.shown.isEmpty)
        XCTAssertTrue(env.alert.shown.isEmpty)
    }

    func testRestyleOfAHiddenNoticeDoesNothing() {
        let env = harness()
        env.center.receive(notice("a", at: env.clock))
        env.center.hide(id: "a")

        env.center.restyle(notice("a", displayOverride: .style(.now), at: env.clock))

        XCTAssertTrue(env.alert.shown.isEmpty)
        XCTAssertTrue(env.toast.shownIDs.isEmpty)
    }

    // MARK: Unknown ids

    /// center-cmd-009
    func testUnknownIDsAreIgnored() {
        let env = harness()

        env.center.hide(id: "nope")
        env.center.restyle(notice("unseen", at: env.clock))

        XCTAssertTrue(env.toast.shown.isEmpty)
        XCTAssertTrue(env.alert.shown.isEmpty)
        XCTAssertTrue(env.handler.calls.isEmpty)
    }
}
