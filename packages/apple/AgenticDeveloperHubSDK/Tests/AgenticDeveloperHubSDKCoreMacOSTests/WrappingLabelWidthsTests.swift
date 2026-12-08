import AppKit
import Testing
@testable import AgenticDeveloperHubSDKCoreMacOS

@MainActor
@Suite("Wrapping label widths")
struct WrappingLabelWidthsTests {

    private func host(width: CGFloat) -> (NSView, NSTextField) {
        let host = NSView(frame: NSRect(x: 0, y: 0, width: width, height: 100))
        let label = NSTextField(wrappingLabelWithString: "a fairly long line of text that wraps")
        label.frame = NSRect(x: 0, y: 0, width: width - 20.4, height: 40)
        host.addSubview(label)
        return (host, label)
    }

    // A main-actor test runs inside a main-queue job, and the main queue never
    // drains re-entrantly: spinning the run loop here would not run the widths'
    // `DispatchQueue.main.async`. Suspending ends the job, so the queue drains.
    private func turn() async throws { try await Task.sleep(for: .milliseconds(50)) }

    @Test("A width is never applied inside the pass, only on the next turn")
    func appliedNextTurn() async throws {
        let (host, label) = host(width: 300)
        let widths = WrappingLabelWidths()
        widths.hostDidLayout(host, labels: [label])
        #expect(label.preferredMaxLayoutWidth == 0)
        try await turn()
        #expect(label.preferredMaxLayoutWidth == 279)
    }

    @Test("Hidden labels and labels within a point are left alone")
    func skips() async throws {
        let (host, label) = host(width: 300)
        label.isHidden = true
        let shown = NSTextField(wrappingLabelWithString: "x")
        shown.frame = NSRect(x: 0, y: 0, width: 100.6, height: 20)
        shown.preferredMaxLayoutWidth = 100
        WrappingLabelWidths().hostDidLayout(host, labels: [label, shown])
        try await turn()
        #expect(label.preferredMaxLayoutWidth == 0)
        #expect(shown.preferredMaxLayoutWidth == 100)
    }

    @Test("At one host width, a label that never settles stops after the cap")
    func capped() async throws {
        let (host, label) = host(width: 300)
        let widths = WrappingLabelWidths()
        var applied = 0
        for step in 0..<10 {
            label.frame.size.width = step.isMultiple(of: 2) ? 200 : 150  // never settles
            let before = label.preferredMaxLayoutWidth
            widths.hostDidLayout(host, labels: [label])
            try await turn()
            if label.preferredMaxLayoutWidth != before { applied += 1 }
        }
        #expect(applied == WrappingLabelWidths.maxSettlingPasses)
    }

    @Test("A new host width starts the count again")
    func newWidthResets() async throws {
        let (host, label) = host(width: 300)
        let widths = WrappingLabelWidths()
        for step in 0..<WrappingLabelWidths.maxSettlingPasses {
            label.frame.size.width = step.isMultiple(of: 2) ? 200 : 150
            widths.hostDidLayout(host, labels: [label])
            try await turn()
        }
        host.frame.size.width = 400
        label.frame.size.width = 380
        widths.hostDidLayout(host, labels: [label])
        try await turn()
        #expect(label.preferredMaxLayoutWidth == 380)
    }
}
