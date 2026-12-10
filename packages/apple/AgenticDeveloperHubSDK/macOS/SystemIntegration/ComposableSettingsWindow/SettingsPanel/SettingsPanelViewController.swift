import AppKit
import Foundation
import SwiftUI

extension ComposableSettings {

    /// Base class for every settings panel. One instance is hosted in the
    /// right-hand detail pane of a `SplitViewController`; the sidebar metadata
    /// lives on the panel itself via the open overrides below. The panel *is* the
    /// list item — no wrapper struct.
    @MainActor
    open class SettingsPanelViewController: NSViewController, ComposableSettingsPanel {

        /// This is what is user for the settings panel list
        public let descriptor: SettingsPanelDescriptor

        public let settingsView = PanelView()

        /// Reference prose for the detail pane's help drawer; `nil` means this
        /// panel offers none, and the drawer shows its empty state rather than
        /// the help button disappearing. See `ComposableSettingsPanel.helpContent`.
        ///
        /// Redeclared here (rather than left to the protocol's extension default)
        /// so subclass overrides are actually reached: a protocol extension's
        /// default is bound at the point of conformance — this class — and a
        /// subclass property that merely shadows it is invisible through the
        /// `any ComposableSettingsPanel` the split holds. `hostsOwnScroll` below
        /// is redeclared for the same reason.
        open var helpContent: PanelHelp? { nil }

        /// A plain panel holds no selection, so what it shows is its own help —
        /// plus the explanations its settings carry, which `GroupView` hands
        /// here rather than drawing under the controls (see
        /// `ExplainedSettingsView`). Redeclared for the same dispatch reason as
        /// `helpContent`.
        open var effectiveHelpContent: PanelHelp? {
            Self.help(helpContent, adding: isViewLoaded ? Self.groups(in: view) : [])
        }

        /// Every group in `root`'s tree, top to bottom — found by walking rather
        /// than asked of `settingsView`, because a panel may lay its groups out
        /// in a stack of its own.
        static func groups(in root: NSView) -> [GroupView] {
            root.subviews.flatMap { subview -> [GroupView] in
                if let group = subview as? GroupView { return [group] }
                return groups(in: subview)
            }
        }

        /// `help` with each group's notes filed under the topic of the same
        /// title, or under a new topic after the authored ones. A note whose text
        /// the authored help already says is left out, so a panel that wrote its
        /// help by hand is not told everything twice.
        static func help(_ help: PanelHelp?, adding groups: [GroupView]) -> PanelHelp? {
            var topics = help?.topics ?? []
            for group in groups where !group.helpNotes.isEmpty {
                let title = group.title ?? "Settings"
                let index = topics.firstIndex { $0.title == title }
                let said = index.map { topics[$0].body } ?? ""
                let fresh = group.helpNotes.filter { !said.contains($0.text) }.map(\.paragraph)
                guard !fresh.isEmpty else { continue }
                let body = ([said].filter { !$0.isEmpty } + fresh).joined(separator: "\n\n")
                if let index {
                    topics[index] = .init(title: title, body: body)
                } else {
                    topics.append(.init(title: title, body: body))
                }
            }
            return topics.isEmpty ? nil : PanelHelp(topics: topics)
        }

        open var hostsOwnScroll: Bool { false }

        /// Nothing by default: a panel built from `GroupView`s is read off
        /// its own labels once it has been opened. Override on a panel whose
        /// content is SwiftUI, or one worth finding before its first visit.
        /// Redeclared for the same dispatch reason as `helpContent`.
        open var searchKeywords: [String] { [] }

        open override func loadView() {
            self.view = settingsView
        }

        public init(with descriptor: SettingsPanelDescriptor? = nil) {
            if let descriptor {
                self.descriptor = descriptor
            } else {
                self.descriptor = SettingsPanelDescriptor()
            }
            super.init(nibName: nil, bundle: nil)
        }

        public required init?(coder: NSCoder) {
            fatalError("init(coder:) has not been implemented")
        }

        public func addGroup(_ group: GroupView) {
            self.settingsView.addGroup(group)
        }

        /// Hosts SwiftUI `content` as this panel's view, in the one configuration
        /// that cannot resize the settings window.
        ///
        /// `NSHostingView` defaults to `.standardBounds`, which installs *required*
        /// min- and max-size constraints derived from the SwiftUI content's own
        /// sizing. The detail pane pins a panel to its edges, so those constraints
        /// are the window's: a panel whose content is a stack of cards has a finite
        /// ideal height, and selecting it collapsed the window to that height and
        /// held it there.
        ///
        /// Only `.intrinsicContentSize` survives. `PanelScrollView`'s document
        /// still reads it, so content taller than the pane scrolls instead of being
        /// clipped — but an intrinsic size is a hugging-priority preference, not a
        /// limit the window has to obey. Panel content never sizes this window;
        /// the window sizes the panel.
        ///
        /// Content the detail pane scrolls (the default) is measured at the
        /// width it is given (`WidthFittingHostingView`): an `NSHostingView`
        /// reports its content's *ideal* height, every line unwrapped, so in a
        /// narrow pane or at a large text size wrapped text was taller than
        /// the view, and SwiftUI spilled it past the top and bottom edges,
        /// cutting off the first heading where no scrolling could reach it.
        /// `scrollsItself` content (a `List`, for a `hostsOwnScroll` panel)
        /// fills the pane instead and keeps a plain hosting view.
        public static func hostingView(for content: some View, scrollsItself: Bool = false) -> NSView {
            if !scrollsItself { return WidthFittingHostingView(content: content) }
            let hosting = NSHostingView(rootView: content)
            hosting.sizingOptions = [.intrinsicContentSize]
            hosting.translatesAutoresizingMaskIntoConstraints = false
            return hosting
        }
    }

    /// Hosts SwiftUI content whose height follows its width: its intrinsic
    /// height is the content's height at the view's current width, every
    /// wrapping label wrapped, so the scroll view around it scrolls to the
    /// last line and the first is never cut off. It carries no size
    /// constraints (only an intrinsic size), so it never sizes the window.
    ///
    /// One `NSHostingController` both draws and measures, so the content is
    /// built once (a panel's `onChange` runs once). The root is fixed to its
    /// ideal height at the proposed width, inside a frame that fills the view
    /// top-leading: proposed a height of 0 it measures the content, proposed
    /// the view's own height it fills it.
    @MainActor
    final class WidthFittingHostingView<Content: View>: NSView {

        /// Tells the view its content's laid-out size changed. A reference,
        /// so the root can be built before the view it reports to exists.
        @MainActor
        final class ChangeSignal {
            var fire: (() -> Void)?
        }

        /// The content fixed to its ideal height at the proposed width, in a
        /// frame that fills the view from the top-leading corner. A change in
        /// the content's own size (new rows, a longer label, a new text size)
        /// is the signal to measure again.
        struct Root: View {
            let content: Content
            let signal: ChangeSignal
            var body: some View {
                content
                    .fixedSize(horizontal: false, vertical: true)
                    .onGeometryChange(for: CGSize.self) { $0.size } action: { _ in signal.fire?() }
                    .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
            }
        }

        let controller: NSHostingController<Root>
        private let signal: ChangeSignal
        private var measuredWidth: CGFloat = -1
        private var measured = NSSize(width: NSView.noIntrinsicMetric, height: NSView.noIntrinsicMetric)

        init(content: Content) {
            let signal = ChangeSignal()
            self.signal = signal
            controller = NSHostingController(rootView: Root(content: content, signal: signal))
            super.init(frame: .zero)
            translatesAutoresizingMaskIntoConstraints = false
            // No sizing options: `.preferredContentSize` adds width and height
            // constraints at priority 501 to the hosting view, above a
            // window's 500 hold on its size, so the content's unwrapped ideal
            // width could widen the window. The content's own size change,
            // reported by `Root`, is the signal to measure again.
            controller.sizingOptions = []
            let hosted = controller.view
            hosted.translatesAutoresizingMaskIntoConstraints = false
            addSubview(hosted)
            NSLayoutConstraint.activate([
                hosted.topAnchor.constraint(equalTo: topAnchor),
                hosted.leadingAnchor.constraint(equalTo: leadingAnchor),
                hosted.trailingAnchor.constraint(equalTo: trailingAnchor),
                hosted.bottomAnchor.constraint(equalTo: bottomAnchor)
            ])
            signal.fire = { [weak self] in self?.contentChanged() }
        }

        @available(*, unavailable)
        required init?(coder: NSCoder) { fatalError() }

        /// The content's size at `width`: the narrowest it can be laid out
        /// (anything narrower scrolls sideways) and its height there.
        func fittingSize(atWidth width: CGFloat) -> NSSize {
            let minimum = controller.sizeThatFits(in: .zero).width
            let height = controller.sizeThatFits(in: CGSize(width: max(width, minimum), height: 0)).height
            return NSSize(width: ceil(minimum), height: ceil(height))
        }

        override var intrinsicContentSize: NSSize {
            let width = bounds.width
            guard width > 0 else { return measured }
            if width != measuredWidth {
                measured = fittingSize(atWidth: width)
                measuredWidth = width
            }
            return measured
        }

        override func setFrameSize(_ newSize: NSSize) {
            let widthChanged = newSize.width != frame.width
            super.setFrameSize(newSize)
            if widthChanged { invalidateIntrinsicContentSize() }
        }

        private func contentChanged() {
            measuredWidth = -1
            invalidateIntrinsicContentSize()
        }
    }
}
