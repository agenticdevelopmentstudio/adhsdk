import AgenticDeveloperHubSDKCore
import AppKit

/// A settings panel whose settings are all one card's, shown under that
/// card's heading: for a panel that is not a `PanelView` of groups (a list
/// beside a detail, as Accounts, AI Providers and Themes are), which cannot
/// take a heading among its own groups.
///
/// The heading sits at the top, inset as a panel's content is; the panel's
/// own view fills the rest, scrolling itself if it does and wrapped in a
/// `PanelScrollView` if it does not. It is the panel in the sidebar: its
/// descriptor is the content's own object, so a title or heading given to
/// either is given to both, and its help and search words are the
/// content's.
@MainActor
public final class ApplicationSuiteCardPanel: NSViewController, ComposableSettingsPanel {

    /// The card the content's settings belong to.
    public let card: ComposableSettings.ScopeCard

    /// The panel shown under the heading.
    public let content: any ComposableSettingsPanel

    /// The heading, once the view has loaded.
    public private(set) var heading: ComposableSettings.PanelHeadingView?

    public init(card: ComposableSettings.ScopeCard, content: any ComposableSettingsPanel) {
        self.card = card
        self.content = content
        super.init(nibName: nil, bundle: nil)
    }

    @available(*, unavailable)
    public required init?(coder: NSCoder) { fatalError("init(coder:) has not been implemented") }

    // MARK: - ComposableSettingsPanel

    public var descriptor: ComposableSettings.SettingsPanelDescriptor { content.descriptor }

    /// Always: the heading stays put and the content below it scrolls (or
    /// is scrolled) on its own.
    public var hostsOwnScroll: Bool { true }

    public var helpContent: ComposableSettings.PanelHelp? { content.helpContent }

    public var effectiveHelpContent: ComposableSettings.PanelHelp? { content.effectiveHelpContent }

    public var searchKeywords: [String] { content.searchKeywords }

    // MARK: - View

    public override func loadView() {
        let root = NSView()
        root.translatesAutoresizingMaskIntoConstraints = false
        let heading = card.makeHeading()
        self.heading = heading
        addChild(content)
        let body: NSView
        if content is ComposableSettings.SplitViewController || content.hostsOwnScroll {
            body = content.view
        } else {
            let scroll = ComposableSettings.PanelScrollView()
            scroll.setContent(content.view)
            body = scroll
        }
        body.translatesAutoresizingMaskIntoConstraints = false
        root.addSubview(heading)
        root.addSubview(body)
        let inset = ComposableSettings.SettingsLayout.default[.panelInset]
        // The heading takes the height its title needs and the content the
        // rest; with nothing to say so, a short content (one account) let
        // the heading's stack stretch over most of the panel.
        let headingHugs = heading.heightAnchor.constraint(equalToConstant: 0)
        headingHugs.priority = .defaultHigh
        NSLayoutConstraint.activate([
            headingHugs,
            heading.topAnchor.constraint(equalTo: root.topAnchor, constant: inset),
            heading.leadingAnchor.constraint(equalTo: root.leadingAnchor, constant: inset),
            heading.trailingAnchor.constraint(equalTo: root.trailingAnchor, constant: -inset),
            body.topAnchor.constraint(
                equalTo: heading.bottomAnchor, constant: ComposableSettings.SettingsLayout.default[.groupSpacing]),
            body.leadingAnchor.constraint(equalTo: root.leadingAnchor),
            body.trailingAnchor.constraint(equalTo: root.trailingAnchor),
            body.bottomAnchor.constraint(equalTo: root.bottomAnchor)
        ])
        view = root
    }
}
