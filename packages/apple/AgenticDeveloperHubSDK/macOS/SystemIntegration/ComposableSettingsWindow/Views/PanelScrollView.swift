import AppKit
import AgenticDeveloperHubSDKCoreUI

extension ComposableSettings {

    /// The canonical scroll host for panel content: a flipped document so content
    /// top-anchors (settings read top-to-bottom), content width pinned to the
    /// viewport (fills + wrapping labels wrap; the content's fitting size never
    /// drives the pane or the window) and height at least the viewport (fills, or
    /// scrolls vertically when taller). `SplitViewController` wraps every
    /// non-self-scrolling panel in one; master/detail pickers host their detail
    /// panes in one so rebuilt content can never tug the divider.
    @MainActor
    public final class PanelScrollView: NSScrollView {

        private let document = TopAnchoredFlippedView()

        public init() {
            super.init(frame: .zero)
            translatesAutoresizingMaskIntoConstraints = false
            drawsBackground = false
            hasVerticalScroller = true
            hasHorizontalScroller = true
            autohidesScrollers = true
            document.translatesAutoresizingMaskIntoConstraints = false
            documentView = document
            NSLayoutConstraint.activate([
                document.topAnchor.constraint(equalTo: contentView.topAnchor),
                document.leadingAnchor.constraint(equalTo: contentView.leadingAnchor)
            ])
            // `tile()` alone misses a pane that narrows because a neighbouring
            // split column widened (a model list growing to fit a longer name):
            // the content kept the old, wider floor and the pane scrolled
            // sideways with its right edge cut off. The clip view's frame is the
            // visible width itself, so every change to it is followed here.
            contentView.postsFrameChangedNotifications = true
            frameObserver = NotificationCenter.default.addObserver(
                forName: NSView.frameDidChangeNotification, object: contentView, queue: nil
            ) { [weak self] _ in
                MainActor.assumeIsolated { self?.followVisibleWidth() }
            }
        }

        @available(*, unavailable)
        public required init?(coder: NSCoder) { fatalError() }

        isolated deinit {
            if let frameObserver { NotificationCenter.default.removeObserver(frameObserver) }
        }

        /// The hosted content's width floor and its fill-the-pane preference,
        /// both constants kept at the visible width by ``followVisibleWidth()``.
        private var contentWidthConstraints: [NSLayoutConstraint] = []
        private var frameObserver: (any NSObjectProtocol)?

        /// Marks the content width pair, so the next scroll view to host the
        /// same content finds and drops it.
        static let contentWidthIdentifier = "PanelScrollView.contentWidth"

        private var visibleWidth: CGFloat { max(contentView.bounds.width, 0) }

        /// The visible width the content is held to, for tests.
        var contentWidthConstant: CGFloat? { contentWidthConstraints.first?.constant }

        public override func tile() {
            super.tile()
            followVisibleWidth()
        }

        /// Holds the content to the visible width, whatever changed it.
        func followVisibleWidth() {
            let width = visibleWidth
            for constraint in contentWidthConstraints where constraint.constant != width {
                constraint.constant = width
            }
        }

        /// Install `view` as the hosted content, replacing any previous content
        /// (and thereby resetting the scroll position to the top).
        public func setContent(_ view: NSView) {
            document.subviews.forEach { $0.removeFromSuperview() }
            // The width constraints name the content alone, so they live on
            // the content and survive its removal from a document. A panel
            // shown again gets a new scroll view (`SplitViewController.show`):
            // left in place, the old scroll view's floor (the wider pane it
            // last saw) kept the panel past the right edge of the new, narrower
            // one, which then scrolled sideways. Every scroll view's pair is
            // dropped before this one installs its own.
            let earlier = view.constraints.filter { $0.identifier == Self.contentWidthIdentifier }
            NSLayoutConstraint.deactivate(contentWidthConstraints + earlier)
            contentWidthConstraints = []
            view.translatesAutoresizingMaskIntoConstraints = false
            document.addSubview(view)
            // The content's width is a *constant* fed from the visible width in
            // `tile()`, never a constraint to the clip view. Tied to the clip
            // view, a row that needs more width (a popup beside two buttons)
            // widened the clip view and, through it, the split this panel sits
            // in — so choosing a panel moved the sidebar the reader had sized.
            // A constant cannot reach back up: the content fills the visible
            // width at a priority wrapping labels (250) yield to, and anything
            // that truly cannot fit (750) scrolls sideways instead.
            let minimum = view.widthAnchor.constraint(greaterThanOrEqualToConstant: visibleWidth)
            let fill = view.widthAnchor.constraint(equalToConstant: visibleWidth)
            fill.priority = .defaultHigh - 1
            minimum.identifier = Self.contentWidthIdentifier
            fill.identifier = Self.contentWidthIdentifier
            contentWidthConstraints = [minimum, fill]
            NSLayoutConstraint.activate([
                view.topAnchor.constraint(equalTo: document.topAnchor),
                view.leadingAnchor.constraint(equalTo: document.leadingAnchor),
                view.trailingAnchor.constraint(equalTo: document.trailingAnchor),
                view.bottomAnchor.constraint(equalTo: document.bottomAnchor),
                minimum,
                fill,
                view.heightAnchor.constraint(greaterThanOrEqualTo: contentView.heightAnchor)
            ])
        }
    }
}
