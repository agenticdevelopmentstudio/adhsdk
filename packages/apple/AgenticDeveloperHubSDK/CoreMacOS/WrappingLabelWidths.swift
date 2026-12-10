import AppKit

/// Keeps wrapping labels' `preferredMaxLayoutWidth` equal to the width layout
/// gave them, without touching a label inside a layout pass.
///
/// Setting the width inside `layout()` invalidates the label's intrinsic size
/// mid-pass. When its new height moves its own width (a scroller appears, a
/// stack redistributes) the window loops until AppKit raises "more Update
/// Constraints in Window passes than views" and the app crashes. Seen live in
/// the agent permissions table and the chat rows.
///
/// The host calls `hostDidLayout(_:labels:)` from `layout()` after
/// `super.layout()`. Widths are applied on the next run-loop turn, at most once
/// per turn. While the host's width stays the same, at most `maxSettlingPasses`
/// turns re-apply them, so labels that never settle cost a few passes, not a hang.
@MainActor
public final class WrappingLabelWidths {

    /// Turns allowed at one host width before the labels are left as they are.
    public static let maxSettlingPasses = 4

    private var hostWidth: CGFloat = -1
    private var passesAtWidth = 0
    private var scheduled = false

    public init() {}

    /// Notes a finished layout pass of `host`; schedules the labels' widths when
    /// any shown label's width differs from its wrapping width by a point or more.
    public func hostDidLayout(_ host: NSView, labels: [NSTextField]) {
        let width = host.bounds.width.rounded()
        if width != hostWidth {
            hostWidth = width
            passesAtWidth = 0
        }
        guard !scheduled, passesAtWidth < Self.maxSettlingPasses,
              labels.contains(where: Self.needsWidth) else { return }
        scheduled = true
        passesAtWidth += 1
        // A run-loop block, not the main dispatch queue: the main queue is not
        // drained by a run loop spun from inside a main-queue block (a nested
        // run loop under the main actor's executor), so the widths would wait
        // for that block to return. The common modes include live resize.
        RunLoop.main.perform(inModes: [.common]) { [weak self] in
            MainActor.assumeIsolated {
                self?.scheduled = false
                Self.apply(labels)
            }
        }
    }

    /// Sets each shown label's wrapping width to its current width, rounded down.
    public static func apply(_ labels: [NSTextField]) {
        for label in labels where needsWidth(label) {
            label.preferredMaxLayoutWidth = label.frame.width.rounded(.down)
        }
    }

    private static func needsWidth(_ label: NSTextField) -> Bool {
        let width = label.frame.width.rounded(.down)
        return !label.isHidden && width > 0 && abs(label.preferredMaxLayoutWidth - width) >= 1
    }
}
