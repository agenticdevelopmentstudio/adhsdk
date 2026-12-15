import AppKit

extension ComposableSettings {

    /// Whose settings a run of groups holds, in an app that is one of several
    /// sharing their settings (an application suite): the settings that are
    /// one value for every app, or this app's own.
    ///
    /// A scope is drawn as a heading over the group cards it heads
    /// (``PanelView/addCardHeading(_:)``), never as a card holding cards: the
    /// settings window has one ground with cards on it. A panel shows only
    /// the scopes it has rows for.
    public enum ScopeCard: Equatable, Sendable {
        /// The settings every app shares, titled ``sharedTitle``.
        case shared
        /// The running app's own settings, titled with the app's name.
        case app(String)

        /// The title of the shared card, in every panel and every app.
        public static let sharedTitle = "Shared"

        /// The accessibility identifier of the shared card's heading.
        public static let sharedIdentifier = "settings.card.shared"

        /// The accessibility identifier of the app card's heading.
        public static let appIdentifier = "settings.card.app"

        /// The heading's text.
        public var title: String {
            switch self {
            case .shared: Self.sharedTitle
            case .app(let name): name
            }
        }

        /// The heading's accessibility identifier.
        public var accessibilityIdentifier: String {
            switch self {
            case .shared: Self.sharedIdentifier
            case .app: Self.appIdentifier
            }
        }

        /// The card a heading with `identifier` and `title` is, or nil for a
        /// heading that is not a card's.
        public init?(identifier: String, title: String) {
            switch identifier {
            case Self.sharedIdentifier: self = .shared
            case Self.appIdentifier: self = .app(title)
            default: return nil
            }
        }
    }
}

extension ComposableSettings.ScopeCard {

    /// Marks `heading` as this card's: its accessibility identifier, and its
    /// title as its label.
    @MainActor
    public func mark(_ heading: ComposableSettings.PanelHeadingView) {
        heading.setAccessibilityElement(true)
        heading.setAccessibilityRole(.staticText)
        heading.setAccessibilityLabel(title)
        heading.setAccessibilityIdentifier(accessibilityIdentifier)
    }

    /// A heading for this card standing on its own, for a panel that is not
    /// a `PanelView` (a list beside a detail, under one card).
    @MainActor
    public func makeHeading() -> ComposableSettings.PanelHeadingView {
        let heading = ComposableSettings.PanelHeadingView(title: title)
        mark(heading)
        return heading
    }

    /// One card as a panel shows it: the card and the text of every label,
    /// checkbox and button under its heading, top to bottom, up to the next
    /// card's heading.
    public struct Contents: Equatable, Sendable {
        public let card: ComposableSettings.ScopeCard
        public var texts: [String]

        /// Whether `text` is one of the card's texts.
        public func contains(_ text: String) -> Bool { texts.contains(text) }
    }

    /// The cards `view` shows, in order, read off its view tree: a card
    /// starts at each heading marked as one (``mark(_:)``) and takes every
    /// text after it until the next. Text before the first card belongs to
    /// none and is left out; a hidden view and what is inside it are left out.
    @MainActor
    public static func cards(in view: NSView) -> [Contents] {
        var cards: [Contents] = []
        func walk(_ view: NSView) {
            guard !view.isHidden else { return }
            if let heading = view as? ComposableSettings.PanelHeadingView,
               let card = Self(identifier: heading.accessibilityIdentifier(),
                               title: heading.titleLabel.stringValue) {
                cards.append(Contents(card: card, texts: []))
                return
            }
            if !cards.isEmpty {
                if let button = view as? NSButton, !(view is NSPopUpButton) {
                    if !button.title.isEmpty { cards[cards.count - 1].texts.append(button.title) }
                } else if let field = view as? NSTextField, !field.isEditable {
                    if !field.stringValue.isEmpty { cards[cards.count - 1].texts.append(field.stringValue) }
                }
            }
            view.subviews.forEach(walk)
        }
        walk(view)
        return cards
    }
}

extension ComposableSettings.PanelView {

    /// Adds `card`'s heading over the groups that follow it, carrying the
    /// card's accessibility identifier and its title as its label.
    @discardableResult
    public func addCardHeading(_ card: ComposableSettings.ScopeCard) -> ComposableSettings.PanelHeadingView {
        let heading = addHeading(card.title)
        card.mark(heading)
        return heading
    }
}

extension ComposableSettings.SettingsPanelViewController {

    /// Heads every group this panel adds with `card`: the heading goes into
    /// the panel's view before its groups do, so call it before the view
    /// loads. For a panel whose settings are all one card's.
    @discardableResult
    public func headedByCard(_ card: ComposableSettings.ScopeCard) -> Self {
        precondition(!isViewLoaded, "a card heading goes in before the panel's groups")
        settingsView.addCardHeading(card)
        return self
    }
}
