import AppKit
import AgenticDeveloperHubSDKCore
import AgenticDeveloperHubSDKCoreUI
import AgenticDeveloperHubSDKCoreMacOS
import AgenticDeveloperHubSDKUI

/// How a Markdown pane arranges its Markdown and Preview panes.
public enum MarkdownPaneLayout: String, Codable, Sendable, CaseIterable {
    /// One pane at a time, both as tabs of one frame.
    case singlePane
    /// Both panes, each in its own frame, next to each other.
    case sideBySide
}

/// A Markdown pane's two panes: the source and its rendering.
public enum MarkdownPaneContent: String, Codable, Sendable, CaseIterable {
    case markdown
    case preview

    /// The tab title, tooltip and accessibility label.
    public var title: String {
        switch self {
        case .markdown: return "Markdown"
        case .preview: return "Preview"
        }
    }
}

@MainActor
extension UserSettings {
    /// Whether a Markdown editor opens with one of its panes at a time or
    /// with Markdown and Preview side by side. The last choice made in any
    /// editor; each open editor keeps its own until it is changed there.
    public static let markdownPaneLayout = UserSetting<MarkdownPaneLayout>(
        "markdown.pane.layout", default: .singlePane)

    /// Which pane a single-pane Markdown editor opens on.
    public static let markdownPaneContent = UserSetting<MarkdownPaneContent>(
        "markdown.pane.content", default: .markdown)
}

/// The app's Markdown editor: Markdown, the editable source, and Preview, its
/// rendering, each framed by a tab bar the way the Document pane frames its
/// editors. Every Markdown surface in a pane uses this one — Notations and
/// `.md` documents alike — so a change to it reaches all of them.
///
/// `layoutControl` switches between both panes as tabs of one frame and side
/// by side, each in a frame of its own; the host puts it in its own chrome (a
/// pane's title bar, an editor's navigation bar). In a single pane the tabs
/// pick which pane shows. The tabs have no close buttons; neither pane is
/// ever closed. Both choices are remembered in `UserSettings.markdownPaneLayout`
/// and `.markdownPaneContent`.
@MainActor
public final class MarkdownPaneViewController: NSViewController {

    /// The single-pane / side-by-side control, for the host's chrome.
    public let layoutControl: IconTabBar

    /// Fires on every edit typed into the source.
    public var onTextChange: ((String) -> Void)?

    /// The source. Setting it shows it in both panes at once.
    public var text: String {
        get { source.pane.text }
        set {
            source.pane.text = newValue
            flushPendingRender()
        }
    }

    /// Replaces the source as one undoable edit, reported through
    /// `onTextChange` as typing would be (`MarkdownTextPane.replaceAllText`).
    @discardableResult
    public func replaceAllText(with newText: String) -> Bool {
        source.pane.replaceAllText(with: newText)
    }

    public var isEditable: Bool {
        get { source.pane.isEditable }
        set { source.pane.isEditable = newValue }
    }

    private let source = MarkdownSourceViewController()
    private let preview = MarkdownViewerController(palette: ThemeScope.app.palette)

    /// Single pane: one frame holding both panes as tabs.
    private let singleFrame = MultiTabbedViewController()
    /// Side by side: a frame per pane, each with its one tab.
    private let markdownFrame = MultiTabbedViewController()
    private let previewFrame = MultiTabbedViewController()
    private let splitView = ThemedSplitView(frame: .zero)

    private let markdownTabID = UUID()
    private let previewTabID = UUID()
    /// What the two tabs' buttons are addressed by, `tab-bar.select.<key>`:
    /// never the per-instance ids above, so a script finds the Preview tab
    /// under the same name on every launch (applescript-read-write 1.9).
    /// Fixed per surface where a window holds one of it
    /// (`notations-pane.markdown`, `notations-pane.preview`); per editor where
    /// it can hold several, from the `tabKeyPrefix` the host passes — a
    /// Document editor's layout node id (`document.<node id>.markdown`,
    /// `document.<node id>.preview`), so two Markdown documents side by side
    /// carry four different keys.
    public let markdownTabKey: String
    public let previewTabKey: String

    /// The prefix both tab keys start with, which the two text areas carry
    /// too: `<prefix>.markdown.text` (the source) and `<prefix>.preview.text`
    /// (the rendering), so each editor's text is its own in a window that
    /// shows several (`MarkdownTextAccessibility`, applescript-read-write 1.9).
    public let accessibilityPrefix: String

    /// What the two text areas' labels say they show: the document's name
    /// (`Markdown source of alpha.md`), or nil for `Markdown source`.
    public var accessibilitySubject: String? {
        didSet {
            guard accessibilitySubject != oldValue else { return }
            applyTextAccessibility()
        }
    }

    /// The source's identifier, `<prefix>.markdown.text`.
    public var sourceTextIdentifier: String? { source.pane.textAccessibilityIdentifier }
    /// The rendering's identifier, `<prefix>.preview.text`.
    public var previewTextIdentifier: String? { preview.textAccessibilityIdentifier }

    /// The surface's name the tab keys start with when the host names none:
    /// the layout control's identifier without its `.layout` / `-layout` tail
    /// (`notations-pane.layout` → `notations-pane`,
    /// `document.markdown-layout` → `document.markdown`).
    public static func tabKeyPrefix(forLayoutID layoutID: String) -> String {
        for tail in [".layout", "-layout"] where layoutID.hasSuffix(tail) && layoutID.count > tail.count {
            return String(layoutID.dropLast(tail.count))
        }
        return layoutID
    }

    private var layout: MarkdownPaneLayout = UserSettings.markdownPaneLayout.value
    private var shownContent: MarkdownPaneContent = UserSettings.markdownPaneContent.value

    /// True while the panes are being moved between frames, whose removals
    /// and insertions report tab selections that are not the user's.
    private var isRearranging = false
    private var pendingRender: DispatchWorkItem?
    /// Follows the global layout choice, so a pane already open — in another
    /// project's window, say — takes the layout chosen anywhere else.
    private var layoutObserver: UserSettingObserver<MarkdownPaneLayout>?

    /// `opensOn` picks the pane a single-pane editor starts on, for a surface
    /// that wants one regardless of the last choice (the file browser's `.md`
    /// documents open on Preview); nil starts on the remembered one.
    ///
    /// `tabKeyPrefix` is what the two tab keys start with
    /// (`<prefix>.markdown`, `<prefix>.preview`); nil derives it from
    /// `accessibilityID` (`tabKeyPrefix(forLayoutID:)`), which is right only
    /// for a surface a window holds one of.
    public init(accessibilityID: String = "markdown-pane.layout",
                tabKeyPrefix: String? = nil,
                opensOn initialContent: MarkdownPaneContent? = nil) {
        if let initialContent { shownContent = initialContent }
        let prefix = tabKeyPrefix ?? Self.tabKeyPrefix(forLayoutID: accessibilityID)
        markdownTabKey = "\(prefix).markdown"
        previewTabKey = "\(prefix).preview"
        accessibilityPrefix = prefix
        layoutControl = IconTabBar(
            items: [
                .init(id: MarkdownPaneLayout.singlePane.rawValue, symbol: "square", title: "Single Pane"),
                .init(id: MarkdownPaneLayout.sideBySide.rawValue, symbol: "square.split.2x1", title: "Side by Side")
            ],
            accessibilityID: accessibilityID)
        super.init(nibName: nil, bundle: nil)
        applyTextAccessibility()
    }

    private func applyTextAccessibility() {
        source.pane.setTextAccessibility(
            identifier: MarkdownTextAccessibility.sourceIdentifier(prefix: accessibilityPrefix),
            label: MarkdownTextAccessibility.sourceLabel(subject: accessibilitySubject))
        preview.setTextAccessibility(prefix: accessibilityPrefix, subject: accessibilitySubject)
    }

    @available(*, unavailable)
    public required init?(coder: NSCoder) { fatalError("init(coder:) is not supported") }

    /// Puts this editor in `layout` on `content` without recording either as
    /// the user's choice: where one surface starts is not what the others
    /// should follow. A choice made in the editor afterwards is recorded as
    /// usual.
    public func open(in layout: MarkdownPaneLayout, on content: MarkdownPaneContent) {
        self.layout = layout
        shownContent = content
        if isViewLoaded { applyArrangement() }
    }

    isolated deinit {
        pendingRender?.cancel()
    }

    public override func loadView() {
        let container = ThemedBackgroundView(role: .windowBackground)
        layoutControl.onSelect = { [weak self] id in
            guard let self, let layout = MarkdownPaneLayout(rawValue: id) else { return }
            self.choose(layout: layout)
        }
        for frame in [singleFrame, markdownFrame, previewFrame] {
            frame.delegate = self
            frame.keepsTabsOnPrimaryEdge = true
            frame.showsCloseButtons = false
            addChild(frame)
        }
        splitView.dividerStyle = .thin
        splitView.delegate = self
        // Neither pane holds its width over the other, so a drag moves the
        // divider rather than being refused by whichever holds harder.
        splitView.setHoldingPriority(.defaultLow, forSubviewAt: 0)
        splitView.setHoldingPriority(.defaultLow, forSubviewAt: 1)
        splitView.addArrangedSubview(markdownFrame.view)
        splitView.addArrangedSubview(previewFrame.view)
        // Equal halves by constraint, solved in the same pass as everything
        // else. Equalizing with `setPosition` from `viewDidLayout` forced a
        // second synchronous layout of the whole pane on every pass — about
        // 300 ms of main thread per Markdown pane when a project window opened.
        markdownFrame.view.widthAnchor.constraint(equalTo: previewFrame.view.widthAnchor).isActive = true

        let contentViews: [NSView] = [singleFrame.view, splitView]
        var constraints: [NSLayoutConstraint] = []
        for content in contentViews {
            content.translatesAutoresizingMaskIntoConstraints = false
            container.addSubview(content)
            constraints += [
                content.topAnchor.constraint(equalTo: container.topAnchor),
                content.leadingAnchor.constraint(equalTo: container.leadingAnchor),
                content.trailingAnchor.constraint(equalTo: container.trailingAnchor),
                content.bottomAnchor.constraint(equalTo: container.bottomAnchor)
            ]
        }
        NSLayoutConstraint.activate(constraints)
        view = container
        applyArrangement()
    }

    public override func viewDidLoad() {
        super.viewDidLoad()
        source.pane.onTextChange = { [weak self] text in
            self?.scheduleRender()
            self?.onTextChange?(text)
        }
        source.pane.applyTheme(ThemeScope.app.palette)
        layoutObserver = UserSettingObserver(UserSettings.markdownPaneLayout) { [weak self] layout in
            self?.choose(layout: layout)
        }
        view.observeTheme { [weak self] _, palette in
            self?.source.pane.applyTheme(palette)
            self?.preview.palette = palette
        }
    }

    // MARK: - Layout and content

    private func choose(layout: MarkdownPaneLayout) {
        guard layout != self.layout else {
            syncHeader()
            return
        }
        self.layout = layout
        UserSettings.markdownPaneLayout.value = layout
        applyArrangement()
    }

    private func choose(content: MarkdownPaneContent) {
        guard content != shownContent else {
            syncHeader()
            return
        }
        shownContent = content
        UserSettings.markdownPaneContent.value = content
        if layout == .singlePane {
            isRearranging = true
            singleFrame.selectTab(id: tabID(for: content), on: singleFrame.primaryEdge)
            isRearranging = false
        }
        syncHeader()
        if content == .preview { flushPendingRender() }
    }

    /// Puts the two panes in the frames `layout` calls for. Every tab is
    /// taken down first, so a pane is only ever in one frame and the frame it
    /// leaves unmounts it.
    private func applyArrangement() {
        isRearranging = true
        for frame in [singleFrame, markdownFrame, previewFrame] {
            for tab in frame.tabs(on: frame.primaryEdge) { frame.removeTab(id: tab.id) }
        }
        let markdownTab = MultiTabbedViewController.Tab(
            id: markdownTabID, title: MarkdownPaneContent.markdown.title, viewController: source,
            accessibilityKey: markdownTabKey)
        let previewTab = MultiTabbedViewController.Tab(
            id: previewTabID, title: MarkdownPaneContent.preview.title, viewController: preview,
            accessibilityKey: previewTabKey)
        switch layout {
        case .singlePane:
            singleFrame.addTab(markdownTab, on: singleFrame.primaryEdge)
            singleFrame.addTab(previewTab, on: singleFrame.primaryEdge)
            singleFrame.selectTab(id: tabID(for: shownContent), on: singleFrame.primaryEdge)
        case .sideBySide:
            markdownFrame.addTab(markdownTab, on: markdownFrame.primaryEdge)
            previewFrame.addTab(previewTab, on: previewFrame.primaryEdge)
        }
        singleFrame.view.isHidden = layout != .singlePane
        splitView.isHidden = layout != .sideBySide
        isRearranging = false
        syncHeader()
        flushPendingRender()
        view.needsLayout = true
    }

    private func syncHeader() {
        layoutControl.selectedID = layout.rawValue
    }

    private func tabID(for content: MarkdownPaneContent) -> UUID {
        content == .markdown ? markdownTabID : previewTabID
    }

    private func content(forTabID id: UUID) -> MarkdownPaneContent? {
        switch id {
        case markdownTabID: return .markdown
        case previewTabID: return .preview
        default: return nil
        }
    }

    /// Debounced like `MarkdownEditorController`'s preview: a rendering that
    /// repaints on every character makes typing feel slow.
    private func scheduleRender() {
        pendingRender?.cancel()
        let work = DispatchWorkItem { [weak self] in
            MainActor.assumeIsolated { self?.flushPendingRender() }
        }
        pendingRender = work
        DispatchQueue.main.asyncAfter(deadline: .now() + MarkdownEditorController.renderDebounce, execute: work)
    }

    private func flushPendingRender() {
        pendingRender?.cancel()
        pendingRender = nil
        preview.content = source.pane.text
    }
}

extension MarkdownPaneViewController: MultiTabbedViewControllerDelegate {

    /// A tab click in the single-pane frame picks which pane shows.
    public func multiTabbedViewController(
        _ controller: MultiTabbedViewController,
        didSelectTab id: UUID,
        on edge: Edge
    ) {
        guard !isRearranging, controller === singleFrame, let content = content(forTabID: id) else { return }
        choose(content: content)
    }

    /// Neither pane is ever closed. A close that arrives anyway (a menu or a
    /// key) on one of two side-by-side frames leaves the other as a single
    /// pane; in a single pane it is refused.
    public func multiTabbedViewController(
        _ controller: MultiTabbedViewController,
        didRequestCloseTab id: UUID,
        on edge: Edge
    ) {
        guard layout == .sideBySide, let closed = content(forTabID: id) else { return }
        shownContent = closed == .markdown ? .preview : .markdown
        UserSettings.markdownPaneContent.value = shownContent
        choose(layout: .singlePane)
    }

    /// File > New Tab reaches these frames first whenever the keyboard is in
    /// the editor, and they have no tabs to add: hand it on to the nearest
    /// enclosing tabbed container.
    public func multiTabbedViewControllerNeedsNewTab(_ controller: MultiTabbedViewController) {
        var ancestor = parent
        while let candidate = ancestor {
            if let tabbed = candidate as? MultiTabbedViewController {
                tabbed.newTab(nil)
                return
            }
            ancestor = candidate.parent
        }
    }
}

/// The source in a `MarkdownTextPane`, as a view controller so a tab can
/// hold it.
@MainActor
private final class MarkdownSourceViewController: NSViewController {

    let pane = MarkdownTextPane(editable: true)

    init() { super.init(nibName: nil, bundle: nil) }

    @available(*, unavailable)
    required init?(coder: NSCoder) { fatalError("init(coder:) is not supported") }

    override func loadView() { view = pane }
}

/// The side-by-side divider is a line, not a control: it takes no clicks, shows
/// no resize cursor and cannot be dragged. The two panes stay equal halves
/// (an equal-width constraint).
extension MarkdownPaneViewController: NSSplitViewDelegate {
    public func splitView(
        _ splitView: NSSplitView,
        effectiveRect proposedEffectiveRect: NSRect,
        forDrawnRect drawnRect: NSRect,
        ofDividerAt dividerIndex: Int
    ) -> NSRect {
        .zero
    }
}
