import AppKit
import AgenticDeveloperHubSDK

/// A row of icons that picks one of several panels, drawn as Xcode's navigator
/// selector is: AppKit's own segmented control (`native-controls`) — a capsule
/// track with the chosen icon on a rounded accent selection — themed from the
/// palette and sized to its icons rather than to the space it sits in.
///
/// The bar shows a choice and reports a click; what is chosen lives with the
/// caller, which sets `selectedID` back. A click does not move the keyboard —
/// the control gives it back to whatever had it — so a caller whose panel has
/// a list to type into moves the keyboard there itself. Tab does reach it
/// (with full keyboard access, as for every button), and then the arrow keys
/// move between its icons and Space picks one.
@MainActor
public final class IconTabBar: NSView, Themeable {

    public struct Item: Sendable, Equatable {
        public let id: String
        public let symbol: String
        public let title: String

        public init(id: String, symbol: String, title: String) {
            self.id = id
            self.symbol = symbol
            self.title = title
        }
    }

    /// Called with the clicked item's `id`.
    public var onSelect: ((String) -> Void)?

    /// The item drawn as chosen; `nil` for none.
    public var selectedID: String? {
        didSet {
            guard selectedID != oldValue else { return }
            showSelection()
        }
    }

    /// Whether the bar takes clicks. A disabled bar still draws its
    /// selection, dimmed, so it keeps saying what is chosen while the choice
    /// has nothing to act on.
    public var isEnabled: Bool {
        get { control.isEnabled }
        set { control.isEnabled = newValue }
    }

    private let items: [Item]
    private let control: NSSegmentedControl
    private var observer: ThemePaletteObserver?

    /// - Parameter accessibilityID: the control's identifier; its segments are
    ///   radio buttons described by their items' titles.
    public init(items: [Item], accessibilityID: String) {
        self.items = items
        let control = ClickKeepsKeyboardSegmentedControl()
        control.segmentCount = items.count
        control.trackingMode = .selectOne
        for (index, item) in items.enumerated() {
            control.setImage(NSImage(systemSymbolName: item.symbol, accessibilityDescription: item.title) ?? NSImage(),
                             forSegment: index)
        }
        self.control = control
        super.init(frame: .zero)
        translatesAutoresizingMaskIntoConstraints = false

        control.target = self
        control.action = #selector(changed(_:))
        control.segmentDistribution = .fillEqually
        control.translatesAutoresizingMaskIntoConstraints = false
        for (index, item) in items.enumerated() {
            control.setToolTip(item.title, forSegment: index)
            control.setWidth(32, forSegment: index)
        }
        control.accessibilityID(accessibilityID)
        addSubview(control)

        // The view is exactly the control, so a caller that centres it gets a
        // bar that hugs its icons.
        NSLayoutConstraint.activate([
            control.topAnchor.constraint(equalTo: topAnchor),
            control.bottomAnchor.constraint(equalTo: bottomAnchor),
            control.leadingAnchor.constraint(equalTo: leadingAnchor),
            control.trailingAnchor.constraint(equalTo: trailingAnchor)
        ])
        setContentHuggingPriority(.required, for: .horizontal)
        control.setContentHuggingPriority(.required, for: .horizontal)

        observer = ThemePaletteObserver(host: self) { [weak self] palette in self?.applyTheme(palette) }
    }

    @available(*, unavailable)
    public required init?(coder: NSCoder) { fatalError("init(coder:) is not supported") }

    public func applyTheme(_ palette: SemanticPalette) {
        // The track takes its shade from the appearance, so a dark theme gets
        // the dark track whatever the system is set to; the selection is the
        // theme's accent.
        let background = palette.nsColor(.windowBackground).usingColorSpace(.sRGB)
        let isDark = (background?.brightnessComponent ?? 1) < 0.5
        control.appearance = NSAppearance(named: isDark ? .darkAqua : .aqua)
        control.selectedSegmentBezelColor = palette.nsColor(.accent)
    }

    private func showSelection() {
        if let selectedID, let index = items.firstIndex(where: { $0.id == selectedID }) {
            control.selectedSegment = index
        } else {
            control.selectedSegment = -1
        }
    }

    @objc private func changed(_ sender: NSSegmentedControl) {
        let index = sender.selectedSegment
        guard items.indices.contains(index) else { return }
        // The caller owns the choice; put back what it last said until it
        // answers, so a refused pick does not stay drawn.
        showSelection()
        onSelect?(items[index].id)
    }
}

/// A segmented control that Tab reaches but a click does not focus: after a
/// click, the keyboard goes back to whatever had it, so picking a panel with
/// the mouse leaves the typing where it was.
@MainActor
private final class ClickKeepsKeyboardSegmentedControl: NSSegmentedControl {
    override func mouseDown(with event: NSEvent) {
        let before = window?.firstResponder
        super.mouseDown(with: event)
        if let window, window.firstResponder === self, before !== self {
            window.makeFirstResponder(before)
        }
    }
}
