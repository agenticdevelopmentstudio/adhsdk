import AppKit
import AgenticDeveloperHubSDK

/// A layer-backed view filled with a single semantic role color. Use it for
/// window/content backgrounds and panels. Repaints live on theme change.
@MainActor
public final class ThemedBackgroundView: NSView, Themeable {
    public let role: ThemeRole

    /// A specific color to paint instead of the role. This is how a themeable
    /// *setting* — a color a theme names outright, rather than a semantic role
    /// it inherits — reaches a view that otherwise just follows the palette.
    /// `nil` puts it back on the role.
    public var colorOverride: NSColor? {
        didSet { applyTheme(resolvedThemeScope.palette) }
    }
    private var observer: ThemePaletteObserver?

    public init(role: ThemeRole = .windowBackground) {
        self.role = role
        super.init(frame: .zero)
        self.wantsLayer = true
        self.observer = ThemePaletteObserver(host: self) { [weak self] palette in self?.applyTheme(palette) }
    }

    @available(*, unavailable)
    public required init?(coder: NSCoder) { fatalError() }

    public func applyTheme(_ palette: SemanticPalette) {
        layer?.backgroundColor = (colorOverride ?? palette.nsColor(role)).cgColor
    }
}

/// A non-editable label whose text color tracks a `ThemeRole` and whose font
/// tracks a `TextRole` (so both color *and* size/weight follow the theme).
@MainActor
public final class ThemedLabel: NSTextField, Themeable {
    public var role: ThemeRole { didSet { applyTheme(resolvedThemeScope.palette) } }
    public var textRole: TextRole { didSet { applyTheme(resolvedThemeScope.palette) } }

    /// Emphasis *within* the role — a medium field caption, a bold breadcrumb.
    /// `nil` takes the role's own weight, which is what almost every label
    /// wants. It exists because the alternative at those call sites was
    /// `.boldSystemFont(ofSize:)`, which is a font the theme never gets to
    /// choose and a size its scale never reaches.
    public var weight: FontWeight? { didSet { applyTheme(resolvedThemeScope.palette) } }
    private var observer: ThemePaletteObserver?

    public init(
        string: String = "",
        role: ThemeRole = .primaryText,
        textRole: TextRole = .body,
        weight: FontWeight? = nil
    ) {
        self.role = role
        self.textRole = textRole
        self.weight = weight
        super.init(frame: .zero)
        self.isEditable = false
        self.isBordered = false
        self.isBezeled = false
        self.drawsBackground = false
        // The rest of `NSTextField(labelWithString:)`'s defaults, which
        // `init(frame:)` does not give: a field built by frame wraps, breaks on
        // words, and asks for 150 × 64 points. A label does none of that, and
        // every caller of this class uses it as one — a toolbar caption, a table
        // cell, a form value — so a two-line intrinsic height was a caption
        // fighting a 40-point toolbar for room it never needed.
        self.cell?.wraps = false
        self.cell?.usesSingleLineMode = true
        self.lineBreakMode = .byClipping
        self.stringValue = string
        self.observer = ThemePaletteObserver(host: self) { [weak self] palette in self?.applyTheme(palette) }
    }

    @available(*, unavailable)
    public required init?(coder: NSCoder) { fatalError() }

    public func applyTheme(_ palette: SemanticPalette) {
        textColor = palette.nsColor(role)
        font = weight.map { palette.font(textRole, weight: $0) } ?? palette.font(textRole)
    }

    /// A label that wraps onto as many lines as its text needs, at `width`
    /// points — a paragraph or a headline rather than a caption.
    ///
    /// `lineBreakMode` and `maximumNumberOfLines` are ignored while the cell is
    /// in single-line mode, which is the plain init's default, so all four
    /// settings are needed. `preferredMaxLayoutWidth` is what a `fittingSize`
    /// measures the height at; without it the label measures as one long line.
    public static func wrapping(
        _ string: String,
        width: CGFloat,
        role: ThemeRole = .primaryText,
        textRole: TextRole = .body,
        weight: FontWeight? = nil
    ) -> ThemedLabel {
        let label = ThemedLabel(string: string, role: role, textRole: textRole, weight: weight)
        label.cell?.wraps = true
        label.cell?.usesSingleLineMode = false
        label.lineBreakMode = .byWordWrapping
        label.maximumNumberOfLines = 0
        label.preferredMaxLayoutWidth = width
        label.setContentCompressionResistancePriority(.required, for: .vertical)
        label.setContentCompressionResistancePriority(.defaultLow, for: .horizontal)
        return label
    }

    /// An error label's one state change: shows `error`'s description, or empties and
    /// hides the label for nil.
    public func show(error: Error?) {
        stringValue = error?.localizedDescription ?? ""
        isHidden = error == nil
    }
}

/// An SF Symbol tinted with a `ThemeRole`, the icon that goes in front of a
/// title (a window's name in its title bar or toolbar). Repaints live on theme
/// change, so it always matches the `ThemedLabel` beside it.
@MainActor
public final class ThemedSymbolImageView: NSImageView, Themeable {
    public var role: ThemeRole { didSet { applyTheme(resolvedThemeScope.palette) } }
    private var observer: ThemePaletteObserver?

    /// - Parameters:
    ///   - symbolName: the SF Symbol; `nil` shows nothing and hides the view.
    ///   - pointSize: the symbol's size, and the view's side.
    public init(symbolName: String?, role: ThemeRole = .primaryText, pointSize: CGFloat = 13) {
        self.role = role
        super.init(frame: .zero)
        imageScaling = .scaleProportionallyUpOrDown
        setAccessibilityElement(false)
        translatesAutoresizingMaskIntoConstraints = false
        NSLayoutConstraint.activate([
            widthAnchor.constraint(equalToConstant: pointSize + 2),
            heightAnchor.constraint(equalToConstant: pointSize + 2)
        ])
        setContentHuggingPriority(.required, for: .horizontal)
        setContentCompressionResistancePriority(.required, for: .horizontal)
        self.symbolName = symbolName
        self.pointSize = pointSize
        // Set in the initializer, so neither `didSet` above ran.
        reloadImage()
        observer = ThemePaletteObserver(host: self) { [weak self] palette in self?.applyTheme(palette) }
    }

    @available(*, unavailable)
    public required init?(coder: NSCoder) { fatalError() }

    private var pointSize: CGFloat = 13 { didSet { reloadImage() } }

    /// The SF Symbol shown.
    public var symbolName: String? { didSet { reloadImage() } }

    private func reloadImage() {
        image = symbolName.flatMap {
            NSImage(systemSymbolName: $0, accessibilityDescription: nil)?
                .withSymbolConfiguration(.init(pointSize: pointSize, weight: .regular))
        }
        isHidden = image == nil
    }

    public func applyTheme(_ palette: SemanticPalette) {
        contentTintColor = palette.nsColor(role)
    }

    /// `view` with a symbol before it — or `view` alone when there is no symbol.
    public static func leading(_ symbolName: String?, before view: NSView,
                               role: ThemeRole = .primaryText) -> NSView {
        guard let symbolName else { return view }
        let stack = NSStackView(views: [ThemedSymbolImageView(symbolName: symbolName, role: role), view])
        stack.orientation = .horizontal
        stack.alignment = .centerY
        stack.spacing = 5
        return stack
    }
}

/// A label that emphasises the characters a filter matched.
///
/// The ranges are handed in rather than worked out here: what counts as a match
/// belongs to whoever is doing the filtering, and a label that decided for
/// itself would be a second answer to the same question (`dry`). The attributed
/// string is rebuilt on every palette change, because the emphasis is a colour
/// and a weight and both of those are the theme's to say.
@MainActor
public final class ThemedHighlightLabel: NSTextField, Themeable {
    public var role: ThemeRole { didSet { applyTheme(resolvedThemeScope.palette) } }
    public var textRole: TextRole { didSet { applyTheme(resolvedThemeScope.palette) } }
    public var text: String { didSet { applyTheme(resolvedThemeScope.palette) } }
    public var highlightedRanges: [NSRange] { didSet { applyTheme(resolvedThemeScope.palette) } }
    private var observer: ThemePaletteObserver?

    public init(
        string: String = "",
        highlighting ranges: [NSRange] = [],
        role: ThemeRole = .primaryText,
        textRole: TextRole = .body
    ) {
        self.role = role
        self.textRole = textRole
        self.text = string
        self.highlightedRanges = ranges
        super.init(frame: .zero)
        self.isEditable = false
        self.isBordered = false
        self.isBezeled = false
        self.drawsBackground = false
        self.observer = ThemePaletteObserver(host: self) { [weak self] palette in self?.applyTheme(palette) }
    }

    @available(*, unavailable)
    public required init?(coder: NSCoder) { fatalError() }

    public func applyTheme(_ palette: SemanticPalette) {
        let base = palette.font(textRole)
        let string = NSMutableAttributedString(string: text, attributes: [
            .font: base,
            .foregroundColor: palette.nsColor(role)
        ])
        let bold = NSFontManager.shared.convert(base, toHaveTrait: .boldFontMask)
        let whole = NSRange(location: 0, length: (text as NSString).length)
        for range in highlightedRanges where NSIntersectionRange(range, whole) == range {
            string.addAttributes([
                .font: bold,
                .foregroundColor: palette.nsColor(.accent)
            ], range: range)
        }
        attributedStringValue = string
    }
}

/// An editable text field themed from the palette: control-background fill,
/// primary text, body font, and a placeholder in the placeholder-text role.
@MainActor
open class ThemedTextField: NSTextField, Themeable {
    private var observer: ThemePaletteObserver?

    public init(string: String = "") {
        super.init(frame: .zero)
        self.stringValue = string
        self.isEditable = true
        self.isBezeled = true
        self.bezelStyle = .roundedBezel
        self.drawsBackground = true
        self.observer = ThemePaletteObserver(host: self) { [weak self] palette in self?.applyTheme(palette) }
    }

    @available(*, unavailable)
    public required init?(coder: NSCoder) { fatalError() }

    public func applyTheme(_ palette: SemanticPalette) {
        backgroundColor = palette.controlBackgroundColor
        textColor = palette.primaryTextColor
        font = palette.font(.body)
        // Setting the attributed placeholder clears `placeholderString`, so a
        // second pass reads the text back from the attributed one.
        if let placeholder = placeholderString ?? placeholderAttributedString?.string {
            placeholderAttributedString = NSAttributedString(string: placeholder, attributes: [
                .foregroundColor: palette.placeholderTextColor,
                .font: palette.font(.body)
            ])
        }
    }
}

/// A search field whose text, placeholder and fill follow the palette.
/// AppKit still lays it out and draws its magnifier, clear button, text and
/// focus ring with its own cell (`native-controls`); only the bezel's fill
/// and edge are the palette's, drawn by the field's layer.
///
/// The stock bezel is a translucent tint of whatever is behind it, a colour
/// the palette never sees: on Solarized Dark it was lighter than every
/// surface, and the placeholder read at 1.1:1 on it. Over the palette's own
/// fill, the placeholder's `ThemeContrast` requirement (4.5:1 on the control
/// background) is what the reader gets.
///
/// The bezel is a layer, not a `draw` override or a cell that moves the
/// buttons, because either of those leaves AppKit's accessibility element
/// for the search and clear buttons answering with the field's own
/// identifier (two elements with one identifier) instead of the button
/// cell's. The cell (`ThemedSearchFieldCell`) only places the text.
@MainActor
public final class ThemedSearchField: NSSearchField, Themeable {
    private var observer: ThemePaletteObserver?

    public override class var cellClass: AnyClass? {
        get { ThemedSearchFieldCell.self }
        set {}
    }

    /// The bezel's fill; nil (before a palette arrives) leaves the stock bezel.
    public private(set) var fill: NSColor?
    /// The bezel's edge.
    public private(set) var edge: NSColor?

    public init(placeholder: String = "") {
        super.init(frame: .zero)
        self.placeholderString = placeholder
        self.observer = ThemePaletteObserver(host: self) { [weak self] palette in self?.applyTheme(palette) }
        nameButtonCells()
    }

    @available(*, unavailable)
    public required init?(coder: NSCoder) { fatalError() }

    /// The field's search and clear buttons are cells inside it, labelled
    /// Search and Clear from the start, and identified from the field's:
    /// `<identifier>.search` and `<identifier>.clear`, or nothing once the
    /// field's identifier is taken away.
    public override func setAccessibilityIdentifier(_ accessibilityIdentifier: String?) {
        super.setAccessibilityIdentifier(accessibilityIdentifier)
        nameButtonCells()
    }

    /// Labels and identifies the search and clear button cells. AppKit
    /// resets both cells when the control size or the font changes (the text
    /// size scaling the bezel, a theme's font), and a reset cell answers with
    /// the field's own identifier and no label: two elements with one
    /// identifier. So every change that can reset them names them again.
    private func nameButtonCells() {
        guard let cell = cell as? NSSearchFieldCell else { return }
        let id = accessibilityIdentifier()
        cell.searchButtonCell?.setAccessibilityLabel("Search")
        cell.cancelButtonCell?.setAccessibilityLabel("Clear")
        cell.searchButtonCell?.setAccessibilityIdentifier(id.isEmpty ? nil : "\(id).search")
        cell.cancelButtonCell?.setAccessibilityIdentifier(id.isEmpty ? nil : "\(id).clear")
        // Until AppKit has worked out where a button goes, the element it
        // publishes for it answers with the field's identifier, so a field
        // not yet drawn (a pane still waiting for its first display) showed
        // two elements with one identifier. Asking for both rects settles
        // them, drawn or not.
        _ = cell.searchButtonRect(forBounds: bounds)
        _ = cell.cancelButtonRect(forBounds: bounds)
    }

    public override var font: NSFont? {
        get { super.font }
        set {
            super.font = newValue
            nameButtonCells()
            invalidateIntrinsicContentSize()
        }
    }

    /// The control size the caller chose (`.small` in a shelf), which the
    /// text size only ever raises.
    private var chosenControlSize: NSControl.ControlSize = .regular
    private var isScalingControlSize = false

    public override var controlSize: NSControl.ControlSize {
        get { super.controlSize }
        set {
            super.controlSize = newValue
            nameButtonCells()
            guard !isScalingControlSize else { return }
            chosenControlSize = newValue
            scaleControlSize()
        }
    }

    /// AppKit draws a search field's bezel, and places its text, for its
    /// control size, never its font: at the larger text sizes a regular field
    /// kept its regular bezel and clipped the text and placeholder top and
    /// bottom, and a taller frame only moved the text below the bezel. So the
    /// bezel grows with the font, from whatever size the caller chose.
    private func scaleControlSize() {
        guard let font else { return }
        let scaled = Self.controlSize(forPointSize: font.pointSize, chosen: chosenControlSize)
        guard scaled != super.controlSize else { return }
        isScalingControlSize = true
        super.controlSize = scaled
        isScalingControlSize = false
        nameButtonCells()
        invalidateIntrinsicContentSize()
    }

    /// The control size whose bezel holds a line of `pointSize` text: the
    /// chosen one while a regular field would still hold it, then the next
    /// size up that does.
    static func controlSize(
        forPointSize pointSize: CGFloat, chosen: NSControl.ControlSize
    ) -> NSControl.ControlSize {
        if pointSize <= NSFont.systemFontSize(for: .regular) + 1 { return chosen }
        let needed: NSControl.ControlSize
        if pointSize <= NSFont.systemFontSize(for: .large) + 2 {
            needed = .large
        } else if #available(macOS 26.0, *) {
            needed = .extraLarge
        } else {
            needed = .large
        }
        // `needed` is `.large` (3) or `.extraLarge` (4), above `.regular` (0),
        // `.small` (1) and `.mini` (2), so the raw values order these cases.
        return needed.rawValue > chosen.rawValue ? needed : chosen
    }

    public override func layout() {
        super.layout()
        layer?.cornerRadius = bounds.height / 2
    }

    /// Draws the bezel with the palette's fill and edge on the field's layer.
    private func paintBezel() {
        guard let fill else { return }
        (cell as? ThemedSearchFieldCell)?.placesTextForLayerBezel = true
        invalidateIntrinsicContentSize()
        isBezeled = false
        drawsBackground = false
        wantsLayer = true
        layer?.backgroundColor = fill.cgColor
        layer?.borderColor = edge?.cgColor
        layer?.borderWidth = edge == nil ? 0 : 1
        layer?.cornerRadius = bounds.height / 2
    }

    public func applyTheme(_ palette: SemanticPalette) {
        textColor = palette.primaryTextColor
        font = palette.font(.body)
        scaleControlSize()
        nameButtonCells()
        fill = palette.controlBackgroundColor
        edge = palette.borderColor
        paintBezel()
        // Setting the attributed placeholder clears `placeholderString`, so a
        // second pass reads the text back from the attributed one.
        if let placeholder = placeholderString ?? placeholderAttributedString?.string {
            placeholderAttributedString = NSAttributedString(string: placeholder, attributes: [
                .foregroundColor: palette.placeholderTextColor,
                .font: palette.font(.body)
            ])
        }
    }
}

/// `ThemedSearchField`'s cell. Once the field draws its own layer bezel it is
/// unbezeled, and an unbezeled search field cell lays its text out as a
/// plain text field's: the text and placeholder ran edge to edge, top to
/// bottom, so the larger text sizes touched the rounded edge, and the field
/// editor (the text while the field has focus) started at the left edge,
/// over the magnifier, at every size. This cell gives the text a line's
/// height plus padding, centred, between the two buttons, while drawing and
/// while editing. It never moves the buttons (see `ThemedSearchField`).
@MainActor
final class ThemedSearchFieldCell: NSSearchFieldCell {
    /// Padding above and below the line of text.
    static let verticalPadding: CGFloat = 4
    /// Space between a button and the text.
    static let buttonGap: CGFloat = 4

    /// Set once the field paints its layer bezel; before that the stock
    /// bezel places everything.
    var placesTextForLayerBezel = false

    private var lineHeight: CGFloat {
        guard let font else { return NSFont.systemFontSize }
        return ceil(font.ascender - font.descender + font.leading)
    }

    override func searchTextRect(forBounds rect: NSRect) -> NSRect {
        guard placesTextForLayerBezel else { return super.searchTextRect(forBounds: rect) }
        return Self.textRect(
            bounds: rect, lineHeight: lineHeight,
            searchButton: searchButtonRect(forBounds: rect),
            cancelButton: cancelButtonRect(forBounds: rect))
    }

    /// The text's rect in `bounds`: right of the search button, left of the
    /// clear button, one line tall and centred.
    static func textRect(
        bounds: NSRect, lineHeight: CGFloat, searchButton: NSRect, cancelButton: NSRect
    ) -> NSRect {
        let left = searchButton.maxX + buttonGap
        let right = cancelButton.minX - buttonGap
        let height = min(bounds.height, lineHeight)
        return NSRect(
            x: left, y: bounds.minY + floor((bounds.height - height) / 2),
            width: max(0, right - left), height: height)
    }

    override func drawingRect(forBounds rect: NSRect) -> NSRect {
        guard placesTextForLayerBezel else { return super.drawingRect(forBounds: rect) }
        return searchTextRect(forBounds: rect)
    }

    override func titleRect(forBounds rect: NSRect) -> NSRect {
        guard placesTextForLayerBezel else { return super.titleRect(forBounds: rect) }
        return searchTextRect(forBounds: rect)
    }

    override func edit(
        withFrame rect: NSRect, in controlView: NSView, editor textObj: NSText, delegate: Any?, event: NSEvent?
    ) {
        let frame = placesTextForLayerBezel ? searchTextRect(forBounds: rect) : rect
        super.edit(withFrame: frame, in: controlView, editor: textObj, delegate: delegate, event: event)
    }

    // swiftlint:disable:next function_parameter_count
    override func select(
        withFrame rect: NSRect, in controlView: NSView, editor textObj: NSText, delegate: Any?,
        start selStart: Int, length selLength: Int
    ) {
        let frame = placesTextForLayerBezel ? searchTextRect(forBounds: rect) : rect
        super.select(
            withFrame: frame, in: controlView, editor: textObj, delegate: delegate,
            start: selStart, length: selLength)
    }

    override var cellSize: NSSize {
        var size = super.cellSize
        if placesTextForLayerBezel {
            size.height = lineHeight + 2 * Self.verticalPadding
        }
        return size
    }
}

/// A flat, layer-backed button filled with the accent color and an automatically
/// contrasting title. Avoids fighting AppKit's bezel styles so the theme fully
/// controls its appearance.
@MainActor
public final class ThemedButton: NSButton, Themeable {
    private var observer: ThemePaletteObserver?

    public init(title: String, target: AnyObject? = nil, action: Selector? = nil) {
        super.init(frame: .zero)
        self.title = title
        self.target = target
        self.action = action
        self.isBordered = false
        self.bezelStyle = .regularSquare
        self.wantsLayer = true
        self.layer?.cornerRadius = 6
        self.focusRingType = .none
        self.observer = ThemePaletteObserver(host: self) { [weak self] palette in self?.applyTheme(palette) }
    }

    @available(*, unavailable)
    public required init?(coder: NSCoder) { fatalError() }

    public func applyTheme(_ palette: SemanticPalette) {
        layer?.backgroundColor = palette.nsColor(.accent).cgColor
        attributedTitle = NSAttributedString(string: title, attributes: [
            .foregroundColor: palette.onAccentTextColor,
            .font: palette.font(.button)
        ])
    }
}

@MainActor
public extension NSButton {

    /// Paint a stock checkbox's title in the theme's text color and body font.
    ///
    /// The box itself is drawn by the window's appearance (pinned with
    /// ``SemanticPalette/standardAppearance``), but its title takes the
    /// system label color and font unless it is given an attributed one.
    func applyCheckboxTheme(_ palette: SemanticPalette, textRole: TextRole = .body) {
        attributedTitle = NSAttributedString(string: title, attributes: [
            .foregroundColor: palette.primaryTextColor,
            .font: palette.font(textRole)
        ])
    }

    /// Paint a stock push button as the *secondary* action of a themed dialog
    /// (Cancel/Close, sitting beside a blue default button).
    ///
    /// A non-default push button draws *nothing* in these themed windows — no
    /// bezel and no title, though it is enabled, sized, and hit-testable (its
    /// sibling default button, the one with a Return key equivalent, draws
    /// fine). `bezelColor` doesn't rescue it either. So the button leaves the
    /// stock bezel behind and paints itself: an elevated surface one clear step
    /// above the window backdrop, outlined, with primary-emphasis text — the
    /// things that say "enabled".
    ///
    /// Borderless buttons have no bezel padding, so callers give the button its
    /// size (matching the default button beside it) rather than leaning on an
    /// intrinsic size that is now just the title.
    func applySecondaryActionTheme(_ palette: SemanticPalette) {
        isBordered = false
        bezelStyle = .regularSquare
        focusRingType = .none
        wantsLayer = true
        layer?.cornerRadius = 6
        layer?.borderWidth = 1
        layer?.backgroundColor = palette.nsColor(.elevatedSurface).cgColor
        layer?.borderColor = palette.nsColor(.outline).cgColor
        contentTintColor = palette.primaryTextColor
        attributedTitle = NSAttributedString(string: title, attributes: [
            .foregroundColor: palette.primaryTextColor,
            // The theme's button font, like `ThemedButton` — not the control's own
            // `font`, which is never nil on a stock NSButton and so would pin this
            // to AppKit's system font forever.
            .font: palette.font(.button),
            .paragraphStyle: {
                let style = NSMutableParagraphStyle()
                style.alignment = .center
                return style
            }()
        ])
    }
}

/// A push button that fades when it is disabled: the one home of the themed
/// disabled look.
///
/// A stock button greys its own bezel and title when it is off; a button that
/// paints its own fill and carries an explicit `.foregroundColor` on its
/// attributed title does not — a disabled Save looked exactly like an enabled
/// one. Fading the whole control keeps fill, outline and title in step
/// whatever the paint. `ThemedActionButton` is one; a stock button painted
/// with an `apply…ActionTheme(_:)` extension, kept stock for its Return key
/// equivalent, is built as one too.
@MainActor
open class FadingPushButton: NSButton {
    /// The alpha a disabled button fades to.
    public static let disabledAlpha: CGFloat = 0.45

    open override var isEnabled: Bool {
        didSet { alphaValue = isEnabled ? 1 : Self.disabledAlpha }
    }
}

/// A themed action button as a *control* rather than a paint job: it sizes
/// itself from the palette's own button font, and it reacts to being pressed.
///
/// The `apply…ActionTheme(_:)` extensions stay for the stock buttons in dialogs
/// that a caller lays out by hand, and for the ones that must remain
/// `NSButton`s because they carry a key equivalent AppKit only honours on a
/// stock push button. What an extension cannot do is the two things a button in
/// a toolbar needs.
///
/// Its size: a borderless button's intrinsic size is only its title, so callers
/// pinned a hard width instead — and `palette.font(.button)` scales with the
/// theme's `sizeScale`, so at 1.5 the word "Resume" is wider than the 68 points
/// it was given and clips with no ellipsis to say so. Sizing from the title
/// that will actually be drawn cannot go wrong that way.
///
/// Its pressed state: the explicit `.foregroundColor` on the attributed title is
/// precisely what stops AppKit dimming a borderless button's text on mouse-down,
/// so the painted version gave no feedback at all when clicked. The fill answers
/// instead.
@MainActor
public final class ThemedActionButton: FadingPushButton, Themeable {

    /// What the button *means*, which is what decides how it is painted. The
    /// three are the three the palette actually distinguishes: the accent for
    /// the action a dialog is for, an elevated surface for the ones beside it,
    /// and the danger colour for one that destroys something.
    public enum Style: Sendable {
        case primary, secondary, destructive
    }

    public var style: Style {
        didSet { applyTheme(resolvedThemeScope.palette) }
    }

    /// The floor: the stock textured-rounded metrics, so a short title still
    /// looks like a button and a row of them stays even.
    public static let minimumSize = NSSize(width: 68, height: 22)

    /// Room around the title, so a long one is not painted edge to edge.
    private static let padding = NSSize(width: 20, height: 8)

    private var observer: ThemePaletteObserver?

    /// Whether a click into an inactive window both activates and presses the
    /// button. Off by default, as for any `NSButton`; a button in a window that
    /// never becomes key (a non-activating panel) turns it on, or every press
    /// takes two clicks.
    public var acceptsFirstClick = false

    public override func acceptsFirstMouse(for event: NSEvent?) -> Bool { acceptsFirstClick }

    public init(title: String, style: Style = .secondary, target: AnyObject? = nil, action: Selector? = nil) {
        self.style = style
        super.init(frame: .zero)
        self.title = title
        self.target = target
        self.action = action
        self.observer = ThemePaletteObserver(host: self) { [weak self] palette in self?.applyTheme(palette) }
    }

    @available(*, unavailable)
    public required init?(coder: NSCoder) { fatalError() }

    /// Re-titling repaints. The attributed title is built from `title` when the
    /// theme is applied, so assigning `title` alone would change the property
    /// and leave the old word on screen — the bug every caller had to know
    /// about, now the class's own business.
    public override var title: String {
        didSet { applyTheme(resolvedThemeScope.palette) }
    }

    public override var isHighlighted: Bool {
        didSet { paintFill(resolvedThemeScope.palette) }
    }

    public override var intrinsicContentSize: NSSize {
        let title = attributedTitle.size()
        return NSSize(
            width: max(Self.minimumSize.width, ceil(title.width) + Self.padding.width),
            height: max(Self.minimumSize.height, ceil(title.height) + Self.padding.height))
    }

    public func applyTheme(_ palette: SemanticPalette) {
        switch style {
        case .primary:     applyPrimaryActionTheme(palette)
        case .secondary:   applySecondaryActionTheme(palette)
        case .destructive: applyDestructiveActionTheme(palette)
        }
        paintFill(palette)
        invalidateIntrinsicContentSize()
    }

    /// The fill, pressed or at rest. Every style answers a click with the one
    /// `selection` colour, so a row of mixed-style buttons responds
    /// consistently; at rest each returns to the colour its style means.
    ///
    /// It is a separate method from ``applyTheme(_:)`` because `isHighlighted`
    /// changes many times a second while the mouse is down, and re-deriving
    /// fonts and attributed titles on each is work the fill does not need.
    private func paintFill(_ palette: SemanticPalette) {
        let role: ThemeRole
        if isHighlighted {
            role = .selection
        } else {
            switch style {
            case .primary:     role = .accent
            case .secondary:   role = .elevatedSurface
            case .destructive: role = .danger
            }
        }
        layer?.backgroundColor = palette.nsColor(role).cgColor
    }
}

/// The secondary action, which is what this class was before it learned the
/// other two styles. Kept as the name callers already use — it is the style
/// they get by default, so nothing about them changes.
public typealias ThemedSecondaryButton = ThemedActionButton

/// A panel: a layer-backed surface fill with an optional outline stroke and
/// rounded corners. Replaces raw `NSBox`/`.controlBackgroundColor` boxes so the
/// theme drives panel background **and** border/outline color.
@MainActor
public final class ThemedBox: NSView, Themeable {
    public let fillRole: ThemeRole
    public let strokeRole: ThemeRole?
    private var observer: ThemePaletteObserver?

    public init(fill: ThemeRole = .surface, stroke: ThemeRole? = .outline, cornerRadius: CGFloat = 8) {
        self.fillRole = fill
        self.strokeRole = stroke
        super.init(frame: .zero)
        self.wantsLayer = true
        self.layer?.cornerRadius = cornerRadius
        self.layer?.borderWidth = stroke == nil ? 0 : 1
        self.observer = ThemePaletteObserver(host: self) { [weak self] palette in self?.applyTheme(palette) }
    }

    @available(*, unavailable)
    public required init?(coder: NSCoder) { fatalError() }

    public func applyTheme(_ palette: SemanticPalette) {
        layer?.backgroundColor = palette.nsColor(fillRole).cgColor
        if let strokeRole {
            layer?.borderColor = palette.nsColor(strokeRole).cgColor
        }
    }
}

/// A one-point hairline. Defaults to the `border` role; pass `.divider` for a
/// fainter line.
@MainActor
public final class ThemedSeparatorView: NSView, Themeable {
    public let role: ThemeRole
    private var observer: ThemePaletteObserver?

    /// - Parameter axis: the direction the hairline *runs*. A horizontal rule
    ///   is one pixel tall and unconstrained in width; a vertical one is the
    ///   transpose. The default is what every caller before the pane chrome
    ///   wanted, so none of them changed.
    public init(role: ThemeRole = .border, axis: NSUserInterfaceLayoutOrientation = .horizontal) {
        self.role = role
        super.init(frame: .zero)
        self.wantsLayer = true
        // This class activates a constraint on itself, so it only ever makes
        // sense under auto layout — and a caller who forgets this line gets a
        // hairline pinned at (0, 0, 0, 0) by required autoresizing
        // constraints, silently dragging every view positioned off its edges
        // to zero along with it (`InlineChatView`'s composer, once).
        self.translatesAutoresizingMaskIntoConstraints = false
        switch axis {
        case .vertical:
            self.widthAnchor.constraint(equalToConstant: 1).isActive = true
        default:
            self.heightAnchor.constraint(equalToConstant: 1).isActive = true
        }
        self.observer = ThemePaletteObserver(host: self) { [weak self] palette in self?.applyTheme(palette) }
    }

    @available(*, unavailable)
    public required init?(coder: NSCoder) { fatalError() }

    public func applyTheme(_ palette: SemanticPalette) {
        layer?.backgroundColor = palette.nsColor(role).cgColor
    }
}

/// A split view whose divider comes from the palette.
///
/// `NSSplitView` draws its divider from a system color that no theme reaches,
/// so a themed window ends up with a system-grey seam down the middle. This is
/// the one hook AppKit gives for it. Split view *controllers* get it by
/// subclassing `ThemedSplitViewController` rather than assigning this directly.
@MainActor
open class ThemedSplitView: NSSplitView, Themeable {
    private var observer: ThemePaletteObserver?

    public override init(frame frameRect: NSRect) {
        super.init(frame: frameRect)
        // `NSSplitView` is born stacked, but `NSSplitViewController` hands out a
        // side-by-side one — so a controller that swapped in a themed split view
        // and never said otherwise silently turned its sidebar into a header.
        // Match what is being replaced: this subclass exists to recolour a
        // divider, not to reorient a window.
        self.isVertical = true
        self.observer = ThemePaletteObserver(host: self) { [weak self] palette in self?.applyTheme(palette) }
    }

    @available(*, unavailable)
    public required init?(coder: NSCoder) { fatalError() }

    /// Visible to subclasses that paint more than the divider from the theme.
    public private(set) var currentPalette: SemanticPalette = ThemePaletteObserver.currentPalette

    open override var dividerColor: NSColor { currentPalette.nsColor(.divider) }

    open func applyTheme(_ palette: SemanticPalette) {
        currentPalette = palette
        needsDisplay = true
    }
}

/// An `NSSplitViewController` whose divider follows the theme.
///
/// The swap lives in `loadView()` because AppKit allows `splitView` to be
/// assigned only *before* the view is loaded — doing it in `viewDidLoad` raises
/// `NSInternalInconsistencyException` ("The -splitView can only be assigned
/// before the view is loaded"), which AppKit swallows at the top of the run
/// loop and which therefore aborts whatever was mid-way through building the
/// controller. Subclassing keeps that one-shot constraint in one place.
@MainActor
open class ThemedSplitViewController: NSSplitViewController {

    /// The split view to install. Overridable because the assignment is
    /// one-shot and happens here — a subclass that wants a different
    /// `ThemedSplitView` (a wider divider, a differently painted one) has
    /// nowhere else to say so.
    open func makeSplitView() -> ThemedSplitView { ThemedSplitView() }

    open override func loadView() {
        splitView = makeSplitView()
        super.loadView()
    }

    /// A split view with a custom `dividerColor` gets view-backed dividers, and
    /// AppKit asks a view-backed divider whether to hide itself while measuring
    /// the split view inside `viewDidLoad` — before any subclass has added its
    /// items. `NSSplitViewController`'s own implementation indexes
    /// `splitViewItems` unguarded and throws on the empty array, so the answer
    /// for an item that doesn't exist yet has to come from here.
    ///
    /// The upper bound is `dividerIndex + 1`, not `dividerIndex`, because super
    /// answers for the items on **both** sides of the divider — `i` and
    /// `i + 1`. A split with `n` items has `n - 1` dividers, so the last item
    /// has no divider after it and `i == count - 1` is already out of range;
    /// admitting it let super index one past the end and throw
    /// `NSRangeException` from inside this call. That index is not hypothetical
    /// and is not rare in the one case that matters: removing a pane from a
    /// two-item split drops `splitViewItems` to 1 while `NSSplitView` is still
    /// mid-`_updateStackConstraints` and still asking about divider 0. Closing
    /// a pane killed the app.
    ///
    /// The lower bound is the same removal seen one moment earlier. While the
    /// removed item's view is out of `arrangedSubviews` but its item is not yet
    /// out of `splitViewItems`, AppKit's divider walk runs one short and asks
    /// about divider `-1`. Super indexes with it unsigned — `index
    /// 18446744073709551615 beyond bounds [0 .. 0]` — and closing the notes
    /// pane killed the app again, from the same `_updateStackConstraints`.
    open override func splitView(_ splitView: NSSplitView, shouldHideDividerAt dividerIndex: Int) -> Bool {
        guard dividerIndex >= 0, dividerIndex + 1 < splitViewItems.count else { return false }
        return super.splitView(splitView, shouldHideDividerAt: dividerIndex)
    }
}

/// A scroll view whose backdrop tracks the window-background role.
@MainActor
public final class ThemedScrollView: NSScrollView, Themeable {
    private var observer: ThemePaletteObserver?

    /// Hands vertical wheel scrolling to the view around it: for a scroll view
    /// sized to fit its content inside one that scrolls, which would otherwise
    /// swallow the wheel and leave the outer one stuck under the pointer.
    public var passesVerticalScrollToEnclosingView = false

    /// What fills the area its document does not cover. The window's
    /// background by default; a scroll view inside a card takes the card's
    /// fill, so a short table never shows a second shade under its rows.
    public var backgroundRole: ThemeRole = .windowBackground {
        didSet { applyTheme(ThemePaletteObserver.currentPalette) }
    }

    public override func scrollWheel(with event: NSEvent) {
        if passesVerticalScrollToEnclosingView, abs(event.scrollingDeltaY) >= abs(event.scrollingDeltaX),
           let outer = superview?.enclosingScrollView {
            outer.scrollWheel(with: event)
        } else {
            super.scrollWheel(with: event)
        }
    }

    public override init(frame frameRect: NSRect) {
        super.init(frame: frameRect)
        self.drawsBackground = true
        self.observer = ThemePaletteObserver(host: self) { [weak self] palette in self?.applyTheme(palette) }
    }

    @available(*, unavailable)
    public required init?(coder: NSCoder) { fatalError() }

    public func applyTheme(_ palette: SemanticPalette) {
        backgroundColor = palette.nsColor(backgroundRole)
    }
}

/// A table whose backdrop tracks a semantic role. A plain `NSTableView` fills
/// itself with the system `controlBackgroundColor`, painting over whatever
/// themed scroll view hosts it — so a list stays system-grey inside an otherwise
/// themed window. Defaults to `surface` so a list reads as its own plane against
/// `windowBackground`; pass `.windowBackground` to make it disappear into the
/// window instead.
///
/// Alternating row colors are off because they come from a system color pair the
/// palette has no say in; a themed list gets its banding, if any, from row views.
@MainActor
public final class ThemedTableView: NSTableView, Themeable {
    public let role: ThemeRole
    private var observer: ThemePaletteObserver?

    public init(role: ThemeRole = .surface) {
        self.role = role
        super.init(frame: .zero)
        self.usesAlternatingRowBackgroundColors = false
        self.observer = ThemePaletteObserver(host: self) { [weak self] palette in self?.applyTheme(palette) }
    }

    @available(*, unavailable)
    public required init?(coder: NSCoder) { fatalError() }

    public func applyTheme(_ palette: SemanticPalette) {
        backgroundColor = palette.nsColor(role)
        gridColor = palette.nsColor(.divider)
    }
}

/// A table header painted from the palette. `NSTableHeaderView` is drawn by
/// the system to its last pixel, so under a themed table it is a band of
/// system grey; this one fills itself with `role` and draws each column's
/// `ThemedTableHeaderCell` (a plain cell gets one) over it.
@MainActor
public final class ThemedTableHeaderView: NSTableHeaderView, Themeable {
    public let role: ThemeRole
    /// What this header and its `ThemedTableHeaderCell`s paint with.
    private(set) var palette: SemanticPalette = ThemePaletteObserver.currentPalette
    private var observer: ThemePaletteObserver?

    public init(role: ThemeRole = .surface) {
        self.role = role
        super.init(frame: NSRect(x: 0, y: 0, width: 0, height: 24))
        self.observer = ThemePaletteObserver(host: self) { [weak self] palette in self?.applyTheme(palette) }
    }

    @available(*, unavailable)
    public required init?(coder: NSCoder) { fatalError() }

    public func applyTheme(_ palette: SemanticPalette) {
        self.palette = palette
        needsDisplay = true
    }

    /// The themed cell that takes a column's plain header cell's place. It
    /// keeps the accessibility identifier and label the table gave the old
    /// cell, which is what a script and VoiceOver address the header by.
    static func themedCell(replacing old: NSTableHeaderCell, title: String) -> ThemedTableHeaderCell {
        let cell = ThemedTableHeaderCell(textCell: title)
        let identifier = old.accessibilityIdentifier()
        if !identifier.isEmpty {
            cell.setAccessibilityIdentifier(identifier)
        }
        if let label = old.accessibilityLabel(), !label.isEmpty {
            cell.setAccessibilityLabel(label)
        }
        return cell
    }

    public override func draw(_ dirtyRect: NSRect) {
        palette.nsColor(role).setFill()
        dirtyRect.fill()
        guard let tableView else { return }
        let sort = tableView.sortDescriptors.first
        for (index, column) in tableView.tableColumns.enumerated() where !column.isHidden {
            let rect = headerRect(ofColumn: index)
            guard rect.intersects(dirtyRect) else { continue }
            let cell: ThemedTableHeaderCell
            if let themed = column.headerCell as? ThemedTableHeaderCell {
                cell = themed
            } else {
                cell = Self.themedCell(replacing: column.headerCell, title: column.title)
                column.headerCell = cell
            }
            cell.draw(withFrame: rect, in: self)
            if let key = sort?.key, key == column.sortDescriptorPrototype?.key, let sort {
                cell.drawSortIndicator(withFrame: rect, in: self, ascending: sort.ascending, priority: 0)
            }
        }
        palette.nsColor(.divider).setFill()
        NSRect(x: bounds.minX, y: isFlipped ? bounds.maxY - 1 : bounds.minY, width: bounds.width, height: 1).fill()
    }
}

/// A column title in the palette's secondary text, with a short divider on
/// its trailing edge, for `ThemedTableHeaderView`.
///
/// It holds no palette of its own: it reads the one of the header view it is
/// drawn in. `NSCell` copies itself with `NSCopyObject`, a bitwise copy that
/// hands the copy any Swift reference the cell stores without retaining it,
/// so a stored palette was freed twice (a SIGSEGV in
/// `ThemedTableHeaderView.draw(_:)`). Keep this subclass free of stored
/// properties; `ThemedControlsTests` checks that it is.
public final class ThemedTableHeaderCell: NSTableHeaderCell {
    /// The palette to draw with in `controlView`: its header view's, or none
    /// (drawn as the system does) anywhere else.
    func palette(in controlView: NSView) -> SemanticPalette? {
        (controlView as? ThemedTableHeaderView)?.palette
    }

    public override func draw(withFrame cellFrame: NSRect, in controlView: NSView) {
        guard let palette = palette(in: controlView) else {
            super.draw(withFrame: cellFrame, in: controlView)
            return
        }
        let font = palette.font(.caption, weight: .medium)
        let title = NSAttributedString(string: stringValue, attributes: [
            .font: font,
            .foregroundColor: palette.nsColor(.secondaryText)
        ])
        let height = title.size().height
        let textRect = NSRect(
            x: cellFrame.minX + 5, y: cellFrame.midY - height / 2,
            width: max(0, cellFrame.width - 10), height: height)
        title.draw(with: textRect, options: [.usesLineFragmentOrigin, .truncatesLastVisibleLine])
        palette.nsColor(.divider).setFill()
        NSRect(x: cellFrame.maxX - 1, y: cellFrame.minY + 5, width: 1, height: cellFrame.height - 10).fill()
    }
}

/// The outline counterpart of `ThemedTableView`, for the same reason it exists:
/// an untinted outline paints the system's table background through whatever
/// the theme put behind it.
///
/// Open so a list that needs its own key handling (the file browser's Return
/// and Option-Return) can subclass it rather than rebuild the theming.
@MainActor
open class ThemedOutlineView: NSOutlineView, Themeable {
    public let role: ThemeRole
    private var observer: ThemePaletteObserver?

    public init(role: ThemeRole = .surface) {
        self.role = role
        super.init(frame: .zero)
        self.usesAlternatingRowBackgroundColors = false
        self.observer = ThemePaletteObserver(host: self) { [weak self] palette in self?.applyTheme(palette) }
    }

    @available(*, unavailable)
    public required init?(coder: NSCoder) { fatalError() }

    public func applyTheme(_ palette: SemanticPalette) {
        backgroundColor = palette.nsColor(role)
        gridColor = palette.nsColor(.divider)
    }
}

/// A table row view whose selection fill uses the `selection` role. Observes the
/// theme so reused row instances repaint live; without this, an AppKit-pooled row
/// keeps the palette captured at creation and draws stale selection after a swap.
@MainActor
open class ThemedTableRowView: NSTableRowView, Themeable {
    public private(set) var palette: SemanticPalette = ThemePaletteObserver.currentPalette
    private var observer: ThemePaletteObserver?

    /// When set, the selected row is drawn as an outlined card: filled with
    /// `elevatedSurface` and stroked with `outline`, in a key or a non-key window
    /// alike. The leading `selectionEdge` bar is kept.
    public var drawsSelectionOutline = false {
        didSet { if drawsSelectionOutline != oldValue { needsDisplay = true } }
    }

    /// An outlined selection never greys out in a non-key window.
    public override var isEmphasized: Bool {
        get { drawsSelectionOutline || super.isEmphasized }
        set { super.isEmphasized = newValue }
    }

    public override init(frame frameRect: NSRect) {
        super.init(frame: frameRect)
        self.observer = ThemePaletteObserver(host: self) { [weak self] palette in self?.applyTheme(palette) }
    }

    @available(*, unavailable)
    public required init?(coder: NSCoder) { fatalError() }

    public func applyTheme(_ palette: SemanticPalette) {
        self.palette = palette
        needsDisplay = true
    }

    /// NSOutlineView adds its disclosure triangle to the row view with an
    /// identifier but no accessibility label, so VoiceOver and an AX client
    /// see an unnamed button. Every themed outline names it here.
    open override func didAddSubview(_ subview: NSView) {
        super.didAddSubview(subview)
        if subview.identifier == NSOutlineView.disclosureButtonIdentifier,
           subview.accessibilityLabel()?.isEmpty ?? true {
            subview.setAccessibilityLabel("Show or hide contents")
        }
    }

    public override func drawSelection(in dirtyRect: NSRect) {
        guard selectionHighlightStyle != .none else { return }
        let rect = bounds.insetBy(dx: 2, dy: 1)
        palette.nsColor(drawsSelectionOutline ? .elevatedSurface : .selection).setFill()
        let path = NSBezierPath(roundedRect: rect, xRadius: 4, yRadius: 4)
        path.fill()
        if drawsSelectionOutline {
            palette.nsColor(.outline).setStroke()
            path.lineWidth = 1
            path.stroke()
        }
        // A theme that sets `selectionEdge` marks the row with a line down its
        // leading edge, clipped to the fill's rounded corners.
        guard palette.selectionEdge.alpha > 0 else { return }
        NSGraphicsContext.saveGraphicsState()
        path.addClip()
        palette.nsColor(.selectionEdge).setFill()
        let edgeX = userInterfaceLayoutDirection == .rightToLeft ? rect.maxX - Self.selectionEdgeWidth : rect.minX
        NSRect(x: edgeX, y: rect.minY, width: Self.selectionEdgeWidth, height: rect.height).fill()
        NSGraphicsContext.restoreGraphicsState()
    }

    private static let selectionEdgeWidth: CGFloat = 2
}

@MainActor
public extension NSTextField {

    /// Paint a stock editable field from the palette.
    ///
    /// `ThemedTextField` is the class to reach for when a call site builds its
    /// own field. This exists for the ones that cannot: an `NSSecureTextField`,
    /// a field a form builds by kind, a field that already carries a target,
    /// action and delegate. Same five properties either way, stated once.
    ///
    /// The placeholder is rebuilt on every apply rather than colored once,
    /// because `placeholderAttributedString` freezes whatever palette was in
    /// force when it was set.
    func applyEditableFieldTheme(_ palette: SemanticPalette) {
        drawsBackground = true
        backgroundColor = palette.controlBackgroundColor
        textColor = palette.primaryTextColor
        font = palette.font(.body)
        // Setting the attributed placeholder clears `placeholderString`, so a
        // second pass reads the text back from the attributed one.
        if let placeholder = placeholderString ?? placeholderAttributedString?.string {
            placeholderAttributedString = NSAttributedString(string: placeholder, attributes: [
                .foregroundColor: palette.placeholderTextColor,
                .font: palette.font(.body)
            ])
        }
    }
}

@MainActor
public extension NSButton {

    /// Paint a stock push button as a themed *primary* action — the default
    /// button of a dialog, the Save of a form.
    ///
    /// The companion to ``applySecondaryActionTheme(_:)``, and it exists for
    /// the same reason: a stock bezel is drawn by the appearance, not the
    /// palette, so a themed window's default button comes out in the system
    /// accent no matter what theme is selected.
    func applyPrimaryActionTheme(_ palette: SemanticPalette) {
        applyFilledActionTheme(fill: palette.accentColor, title: palette.onAccentTextColor, palette: palette)
    }

    /// Paint a stock push button as a themed *destructive* action — a Delete
    /// that should read as dangerous in the theme's own red, not the system's.
    func applyDestructiveActionTheme(_ palette: SemanticPalette) {
        applyFilledActionTheme(fill: palette.dangerColor, title: palette.onAccentTextColor, palette: palette)
    }

    private func applyFilledActionTheme(fill: NSColor, title titleColor: NSColor, palette: SemanticPalette) {
        isBordered = false
        bezelStyle = .regularSquare
        focusRingType = .none
        wantsLayer = true
        layer?.cornerRadius = 6
        layer?.borderWidth = 0
        layer?.backgroundColor = fill.cgColor
        contentTintColor = titleColor
        attributedTitle = NSAttributedString(string: title, attributes: [
            .foregroundColor: titleColor,
            .font: palette.font(.button),
            .paragraphStyle: {
                let style = NSMutableParagraphStyle()
                style.alignment = .center
                return style
            }()
        ])
    }
}
