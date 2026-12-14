//
//  BrowserRecentUserInput.swift
//  AgenticDeveloperHubSDK
//

import Foundation

/// The real inputs the user pressed in the page that no frame user
/// activation (a link activated or a form submitted) has used yet: the
/// public evidence that a frame's link activation or form submission was
/// the user's.
///
/// WebKit reports a script's `anchor.click()` in an iframe, and a scripted
/// click on an `<a download>`, exactly as it reports a real click
/// (`.linkActivated`, `shouldPerformDownload`); the action's user-gesture
/// flag is SPI. The pane's `BrowserWebView` sees every real mouse and key
/// event before WebKit does, so it hands each one here, and each real
/// activating input becomes **one grant**: the first frame activation that
/// needs one (`BrowserActionPolicy.needsUserInput`) spends it (`consume()`).
/// A grant lasts `window` seconds, long enough for a busy page whose click
/// reaches the policy check seconds after the mouse-up; a script that only
/// runs inside the click's handler (WebKit forwards a user gesture through
/// a timer for at most one second) still finds the grant its click left.
/// A script in the page therefore needs a real input, and must spend it
/// before the real activation does.
///
/// Only a real event counts: delivered to the page by its input gate, and
/// not the agent's (`BrowserWebView.deliveringAutomationInput`). Grants are
/// timed on the monotonic clock (`ProcessInfo.systemUptime`), so a step of
/// the wall clock neither ages nor revives one.
@MainActor
final class BrowserRecentUserInput {
    /// Ten seconds: a busy page's click still reaches its policy check in
    /// time, and an unspent grant does not wait around for a script much
    /// longer than that.
    nonisolated static let defaultWindow: TimeInterval = 10

    /// At most this many grants wait at once (a burst of clicks); the oldest
    /// goes first.
    nonisolated static let grantLimit = 8

    /// The events that activate a link or submit a form: a mouse button
    /// released over it, or a key (Return) pressed on a focused one.
    nonisolated static let activatingEvents: Set<String> = ["mouseUp", "otherMouseUp", "keyDown"]

    /// The monotonic clock every window here is timed on.
    nonisolated static func uptime() -> TimeInterval { ProcessInfo.processInfo.systemUptime }

    /// Seconds a real input's grant waits to be spent.
    let window: TimeInterval
    private let now: () -> TimeInterval
    /// The unspent grants, oldest first, by the moment of their input.
    private var grants: [TimeInterval] = []

    /// - Parameters:
    ///   - window: Seconds a grant waits to be spent.
    ///   - now: The monotonic clock, a seam for the tests.
    init(window: TimeInterval = defaultWindow, now: @escaping () -> TimeInterval = BrowserRecentUserInput.uptime) {
        self.window = window
        self.now = now
    }

    /// One input decision of the web view's gate (the input source): a
    /// delivered, unsynthesized activating event grants one frame user
    /// activation (a link activated or a form submitted).
    func record(_ channel: BrowserInputChannel, _ event: String, delivered: Bool, synthesized: Bool) {
        guard delivered, !synthesized, Self.activatingEvents.contains(event) else { return }
        let moment = now()
        dropExpired(moment)
        grants.append(moment)
        if grants.count > Self.grantLimit { grants.removeFirst(grants.count - Self.grantLimit) }
    }

    /// Whether an unspent grant is waiting, without spending it.
    var hasGrant: Bool {
        dropExpired(now())
        return !grants.isEmpty
    }

    /// Spends the oldest unspent grant; false when none is waiting.
    func consume() -> Bool {
        dropExpired(now())
        guard !grants.isEmpty else { return false }
        grants.removeFirst()
        return true
    }

    /// Forgets every grant: the main frame started a new navigation, so no
    /// input on the page it leaves speaks for the next one.
    func clear() {
        grants.removeAll()
    }

    /// Drops grants older than `window`, and any from the future (a clock
    /// that went backwards is no evidence).
    private func dropExpired(_ moment: TimeInterval) {
        grants.removeAll { moment - $0 > window || moment < $0 }
    }
}
