import AppKit

extension ComposableSettings {

    /// A card row that a panel shows and hides itself: set its `isHidden` and the
    /// card closes up around it (padding and divider included) or reopens.
    ///
    /// Hiding a plain row view a card already holds leaves its padded band and
    /// hairline behind, because the card's own row wrapper is what the card's
    /// stack collapses. This one tells the card (``SelfHidingSettingsView``).
    @MainActor
    public final class RevealableRow: NSView, SelfHidingSettingsView {

        public var onVisibilityChange: (() -> Void)?

        public override var isHidden: Bool {
            didSet { if isHidden != oldValue { onVisibilityChange?() } }
        }

        /// An empty row; give it its content with ``setContent(_:)``.
        public init() {
            super.init(frame: .zero)
            translatesAutoresizingMaskIntoConstraints = false
        }

        /// A row holding `content`, edge to edge.
        public convenience init(content: NSView) {
            self.init()
            setContent(content)
        }

        @available(*, unavailable)
        public required init?(coder: NSCoder) { fatalError("init(coder:) has not been implemented") }

        public func setContent(_ content: NSView) {
            content.translatesAutoresizingMaskIntoConstraints = false
            addSubview(content)
            NSLayoutConstraint.activate([
                content.topAnchor.constraint(equalTo: topAnchor),
                content.bottomAnchor.constraint(equalTo: bottomAnchor),
                content.leadingAnchor.constraint(equalTo: leadingAnchor),
                content.trailingAnchor.constraint(equalTo: trailingAnchor)
            ])
        }
    }
}
