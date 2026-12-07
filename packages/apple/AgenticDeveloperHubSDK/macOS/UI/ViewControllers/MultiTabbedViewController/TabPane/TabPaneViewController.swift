import AgenticDeveloperHubSDKCore
import AppKit

/// A tab bar item that describes a session: agent and model, status, name,
/// working directory, branch and summary. Vended by a branch controller,
/// hosted by `MultiTabbedViewController` through `TabItem.viewController`.
@MainActor
public final class TabPaneViewController: NSViewController, TabBarStackedItem {
    public let edge: Edge
    public let tabID: UUID
    public weak var dataSource: TabPaneDataSource?
    public weak var delegate: TabPaneDelegate?

    public var isHighlighted: Bool = false {
        didSet { applyDepth() }
    }

    /// How far the bar says this card stands from the selected one.
    public var stackDepth: Int = 0 {
        didSet { applyDepth() }
    }
    public var onClose: (() -> Void)? {
        didSet { paneView.onClose = onClose }
    }

    /// Whether the card offers a close button. A host whose card stands for
    /// something that cannot be closed turns it off; the default leaves every
    /// other card as it was.
    public var showsCloseButton = true {
        didSet { paneView.closeButton.isHidden = !showsCloseButton }
    }

    /// What the card's accessibility identifiers end with: `tab-pane.<key>`,
    /// `tab-pane.close.<key>` and the rest. The tab's id unless the host names
    /// one, which a card that stands for one fixed thing does, so a script
    /// finds it by a name rather than a UUID (the Coding Partner's `partner`).
    public let accessibilityKey: String

    private(set) lazy var paneView = TabPaneView(edge: edge, tabID: tabID, accessibilityKey: accessibilityKey)

    public init(edge: Edge, tabID: UUID, accessibilityKey: String? = nil) {
        self.edge = edge
        self.tabID = tabID
        self.accessibilityKey = accessibilityKey ?? tabID.uuidString
        super.init(nibName: nil, bundle: nil)
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { nil }

    public override func loadView() {
        view = paneView
        paneView.contextMenuProvider = { [weak self] event in
            guard let self else { return nil }
            return self.delegate?.tabPane(self, contextMenuFor: event)
        }
        applyDepth()
        paneView.onClose = onClose
        paneView.closeButton.isHidden = !showsCloseButton
    }

    /// The bar states selection and depth separately; the card draws from one
    /// number, and this is where the two are reconciled. The `max` is what
    /// keeps them from contradicting each other: a card that is not the
    /// selected one is never the card in front, whatever depth it was last
    /// told — including the initial zero, before any bar has said anything.
    private func applyDepth() {
        paneView.stackDepth = isHighlighted ? 0 : max(1, stackDepth)
    }

    /// Re-reads the data source and resizes. Call after anything it reports changes.
    public func reload() {
        loadViewIfNeeded()
        guard let dataSource else { return }
        let agent = dataSource.tabPaneAgentName(self)
        let model = dataSource.tabPaneModelName(self)
        paneView.agentLabel.stringValue = model.map { "\(agent) · \($0)" } ?? agent
        paneView.setStatusSymbols(dataSource.tabPaneStatusSymbols(self))
        paneView.setActivitySymbol(dataSource.tabPaneActivitySymbol(self))
        let details = dataSource.tabPaneShowsDetails(self)
        paneView.showsDetails = details
        paneView.sessionLabel.stringValue = dataSource.tabPaneSessionName(self)
        paneView.sessionLabel.isHidden = !details
        paneView.directoryLabel.stringValue = Self.abbreviate(dataSource.tabPaneWorkingDirectory(self))
        paneView.directoryLabel.isHidden = !details
        let branch = details ? dataSource.tabPaneBranch(self) : nil
        paneView.branchLabel.stringValue = branch ?? ""
        paneView.branchLabel.isHidden = branch == nil
        let summary = dataSource.tabPaneSummary(self)
        // An empty summary is a placeholder: the two lines are held open for
        // the summary still to come.
        paneView.summaryLabel.stringValue = summary.map { $0.isEmpty ? " \n " : $0 } ?? ""
        paneView.summaryLabel.isHidden = summary == nil
        paneView.applyCompactness()
        title = details ? paneView.sessionLabel.stringValue : paneView.agentLabel.stringValue
        preferredContentSize = paneView.contentSize
    }

    /// `/Users/me/x` → `~/x`; anything else stays absolute.
    static func abbreviate(_ url: URL) -> String {
        let home = FileManager.default.homeDirectoryForCurrentUser.path
        let path = url.path
        return path.hasPrefix(home + "/") ? "~" + path.dropFirst(home.count) : path
    }
}
