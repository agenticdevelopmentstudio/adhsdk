//
//  BrowserRecentUserInput.swift
//  AgenticDeveloperHubSDK
//

import Foundation

/// When the user last pressed something in the page: the public evidence
/// that a frame's link activation was the user's.
///
/// WebKit reports a script's `anchor.click()` in an iframe, and a scripted
/// click on an `<a download>`, exactly as it reports a real click
/// (`.linkActivated`, `shouldPerformDownload`); the action's user-gesture
/// flag is SPI. The pane's `BrowserWebView` sees every real mouse and key
/// event before WebKit does, so it hands each one here, and the action
/// decision asks `isRecent`: a click's policy check follows its mouse-up
/// within milliseconds, and a script that only runs inside the click's
/// handler (WebKit forwards a user gesture through a timer for at most one
/// second) is still covered.
///
/// Only a real event counts: delivered to the page by its input gate, and
/// not the agent's (`BrowserWebView.deliveringAutomationInput`).
@MainActor
final class BrowserRecentUserInput {
    /// One second, WebKit's own limit for carrying a user gesture through a
    /// timer (`UserGestureIndicator`'s forwarding interval).
    nonisolated static let defaultWindow: TimeInterval = 1

    /// The events that activate a link: a mouse button released over it, or
    /// a key (Return) pressed on a focused one.
    nonisolated static let activatingEvents: Set<String> = ["mouseUp", "otherMouseUp", "keyDown"]

    /// Seconds after a real input during which a frame's link activation is
    /// taken to be the user's.
    let window: TimeInterval
    private let now: () -> Date
    private var lastInput: Date?

    /// - Parameters:
    ///   - window: Seconds an input stays recent.
    ///   - now: The clock, a seam for the tests.
    init(window: TimeInterval = defaultWindow, now: @escaping () -> Date = Date.init) {
        self.window = window
        self.now = now
    }

    /// One input decision of the web view's gate (the input source): a
    /// delivered, unsynthesized activating event is remembered as now.
    func record(_ channel: BrowserInputChannel, _ event: String, delivered: Bool, synthesized: Bool) {
        guard delivered, !synthesized, Self.activatingEvents.contains(event) else { return }
        lastInput = now()
    }

    /// Whether a real activating input landed at most `window` seconds ago.
    var isRecent: Bool {
        guard let lastInput else { return false }
        let elapsed = now().timeIntervalSince(lastInput)
        return elapsed >= 0 && elapsed <= window
    }
}
