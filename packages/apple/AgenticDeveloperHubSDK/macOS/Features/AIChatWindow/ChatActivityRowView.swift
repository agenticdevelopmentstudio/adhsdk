import AppKit
import QuartzCore
import AgenticDeveloperHubSDKCore
import AgenticDeveloperHubSDKCoreUI
import AgenticDeveloperHubSDKCoreMacOS

/// One thing an agent did, as a card: what tool, to what, why, and whether it
/// can still be taken back.
///
/// ```
/// ╭──────────────────────────────────────────────────────╮
/// │ ⚙  set_urgency 6 notices → fyi                 [Undo] │
/// │    “dependabot bumps are routine; you asked…”         │
/// ╰──────────────────────────────────────────────────────╯
/// ```
///
/// Everything it shows comes from the message, so a row is rebuilt rather than
/// changed: an Undo click is handed to the host and the row stays as it is
/// until the host sends the row's next state.
///
/// Contract: `cookbook/ai/chat/chat-window/chat-activity-row-view`.
public final class ChatActivityRowView: NSView {

    let message: ChatMessage
    private let row: ChatActivityRow
    let state: ChatActivityRow.State
    private let onUndo: ((ChatMessage) -> Void)?
    private let rowWidth: CGFloat

    /// Set by the first Undo click: one undo is never sent twice.
    private var hasUndone = false

    private let glyph = ChatActivityGlyphView()
    private let titleLabel = NSTextField(wrappingLabelWithString: "")
    private let reasonLabel = NSTextField(wrappingLabelWithString: "")
    private let textColumn = NSStackView()
    private let undoButton = NSButton(title: "Undo", target: nil, action: nil)
    private let undoneLabel = NSTextField(labelWithString: "Undone")
    private let failureLabel = NSTextField(wrappingLabelWithString: "")
    private let columns = NSStackView()

    private static let widthFraction: CGFloat = 0.85
    private static let fontSize: CGFloat = 12
    private static let undoneFontSize: CGFloat = 11
    private static let lineHeightMultiple: CGFloat = 1.45
    private static let glyphColumnWidth: CGFloat = 18
    private static let columnSpacing: CGFloat = 8
    private static let lineSpacing: CGFloat = 2
    private static let verticalPad: CGFloat = 8
    private static let horizontalPad: CGFloat = 10
    private static let undoneAlpha: CGFloat = 0.6

    /// - Parameters:
    ///   - message: an `.activity` message whose detail is an activity row.
    ///   - offeredWidth: the width the transcript offers; the card takes 85%.
    ///   - onUndo: handed the message when Undo is clicked. Without it, an
    ///     undoable row shows its Undo disabled.
    public init(
        message: ChatMessage,
        offeredWidth: CGFloat,
        onUndo: ((ChatMessage) -> Void)? = nil
    ) {
        self.message = message
        let row: ChatActivityRow
        if case .activity(let detail) = message.detail {
            row = detail
        } else {
            // Never reached through the chat view, which draws a row without
            // its detail as a notice; a bare row here still says what it is.
            row = ChatActivityRow(callId: message.id, tool: "", summary: message.text, state: .done)
        }
        self.row = row
        self.state = Self.effectiveState(of: row)
        self.onUndo = onUndo
        self.rowWidth = max(floor(offeredWidth * Self.widthFraction), 80)
        super.init(frame: .zero)
        translatesAutoresizingMaskIntoConstraints = false
        wantsLayer = true
        layer?.cornerRadius = 8
        layer?.borderWidth = 1
        setupSubviews()
        applyState()
        observeTheme { view, palette in view.apply(palette) }
    }

    @available(*, unavailable)
    public required init?(coder: NSCoder) { fatalError() }

    // MARK: - State

    /// The state the row is drawn in: an undoable row with no activity entry to
    /// undo has nothing for Undo to name, so it is drawn as done.
    public static func effectiveState(of row: ChatActivityRow) -> ChatActivityRow.State {
        if row.state == .undoable, row.entryId == nil { return .done }
        return row.state
    }

    /// The glyph drawn in the glyph column.
    var glyphText: String { glyph.text }

    /// Whether the glyph is turning.
    var isGlyphSpinning: Bool { glyph.isSpinning }

    /// The Undo button, when the row offers one.
    var visibleUndoButton: NSButton? { undoButton.isHidden ? nil : undoButton }

    /// What the action column says in words, or nil when it says nothing.
    var actionText: String? {
        if !undoneLabel.isHidden { return undoneLabel.stringValue }
        if !failureLabel.isHidden { return failureLabel.stringValue }
        return nil
    }

    /// The title line as drawn.
    var titleText: NSAttributedString { titleLabel.attributedStringValue }

    /// The reason line, or nil when there is none.
    var reasonText: String? { reasonLabel.isHidden ? nil : reasonLabel.stringValue }

    // MARK: - Build

    private func setupSubviews() {
        for label in [titleLabel, reasonLabel] {
            label.isSelectable = true
            label.translatesAutoresizingMaskIntoConstraints = false
        }
        textColumn.orientation = .vertical
        textColumn.alignment = .leading
        textColumn.spacing = Self.lineSpacing
        textColumn.detachesHiddenViews = true
        textColumn.addArrangedSubview(titleLabel)
        textColumn.addArrangedSubview(reasonLabel)
        textColumn.setContentHuggingPriority(.init(1), for: .horizontal)
        textColumn.translatesAutoresizingMaskIntoConstraints = false

        undoButton.bezelStyle = .push
        undoButton.controlSize = .small
        undoButton.target = self
        undoButton.action = #selector(undoTapped)
        undoButton.accessibilityID("chat-activity.undo")
        undoButton.setContentHuggingPriority(.required, for: .horizontal)
        undoButton.setContentCompressionResistancePriority(.required, for: .horizontal)

        undoneLabel.setContentHuggingPriority(.required, for: .horizontal)
        undoneLabel.setContentCompressionResistancePriority(.required, for: .horizontal)
        failureLabel.translatesAutoresizingMaskIntoConstraints = false

        glyph.translatesAutoresizingMaskIntoConstraints = false

        columns.orientation = .horizontal
        columns.alignment = .top
        columns.spacing = Self.columnSpacing
        columns.detachesHiddenViews = true
        columns.edgeInsets = NSEdgeInsets(top: Self.verticalPad, left: Self.horizontalPad,
                                          bottom: Self.verticalPad, right: Self.horizontalPad)
        columns.translatesAutoresizingMaskIntoConstraints = false
        for view in [glyph, textColumn, undoButton, undoneLabel, failureLabel] {
            columns.addArrangedSubview(view)
        }
        addSubview(columns)

        NSLayoutConstraint.activate([
            widthAnchor.constraint(equalToConstant: rowWidth),
            columns.topAnchor.constraint(equalTo: topAnchor),
            columns.leadingAnchor.constraint(equalTo: leadingAnchor),
            columns.trailingAnchor.constraint(equalTo: trailingAnchor),
            columns.bottomAnchor.constraint(equalTo: bottomAnchor),
            glyph.widthAnchor.constraint(equalToConstant: Self.glyphColumnWidth),
            glyph.heightAnchor.constraint(equalToConstant: Self.glyphColumnWidth),
            // A failure wraps within its column, and the text keeps at least
            // half of what the two share.
            failureLabel.widthAnchor.constraint(lessThanOrEqualTo: textColumn.widthAnchor)
        ])

        let inner = rowWidth - Self.horizontalPad * 2 - Self.glyphColumnWidth - Self.columnSpacing
        titleLabel.preferredMaxLayoutWidth = max(inner, 20)
        reasonLabel.preferredMaxLayoutWidth = max(inner, 20)
        failureLabel.preferredMaxLayoutWidth = max((inner - Self.columnSpacing) / 2, 20)
    }

    /// Re-measures the wrapping labels against the widths they were given.
    public override func layout() {
        super.layout()
        var changed = false
        for label in [titleLabel, reasonLabel, failureLabel] where !label.isHidden {
            let width = label.frame.width
            guard width > 0, label.preferredMaxLayoutWidth != width else { continue }
            label.preferredMaxLayoutWidth = width
            label.invalidateIntrinsicContentSize()
            changed = true
        }
        if changed { needsLayout = true }
    }

    private var reason: String? {
        guard let reason = row.reason, !reason.isEmpty else { return nil }
        return reason
    }

    private func applyState() {
        glyph.text = state == .running ? "◌" : "⚙"
        glyph.isSpinning = state == .running

        reasonLabel.isHidden = reason == nil
        reasonLabel.stringValue = reason.map { "“\($0)”" } ?? ""

        undoButton.isHidden = state != .undoable
        undoButton.isEnabled = onUndo != nil && !hasUndone
        undoButton.setAccessibilityLabel("Undo \(spokenTitle)")
        undoneLabel.isHidden = state != .undone
        if case .failed(let text) = state {
            failureLabel.isHidden = false
            failureLabel.stringValue = text
        } else {
            failureLabel.isHidden = true
        }
        alphaValue = state == .undone ? Self.undoneAlpha : 1

        setAccessibilityElement(true)
        setAccessibilityRole(.group)
        setAccessibilityLabel(accessibilityText)
    }

    /// `<tool> <summary>`, with no stray space when either is missing.
    private var spokenTitle: String {
        [row.tool, row.summary].filter { !$0.isEmpty }.joined(separator: " ")
    }

    private var accessibilityText: String {
        var parts = [spokenTitle]
        if let reason { parts.append(reason) }
        switch state {
        case .running: parts.append("running")
        case .undone: parts.append("undone")
        case .failed(let text): parts.append("failed: \(text)")
        case .done, .undoable: break
        }
        return parts.joined(separator: ", ")
    }

    // MARK: - Theme

    private func apply(_ palette: SemanticPalette) {
        layer?.backgroundColor = palette.nsColor(.surface).cgColor
        layer?.borderColor = palette.nsColor(.border).cgColor

        let base = AIChatBubbleView.bodyFont(for: palette)
        let font = NSFont(descriptor: base.fontDescriptor, size: Self.fontSize) ?? base
        let bold = NSFontManager.shared.convert(font, toHaveTrait: .boldFontMask)
        let paragraph = NSMutableParagraphStyle()
        paragraph.lineHeightMultiple = Self.lineHeightMultiple

        let isUndone = state == .undone
        let toolColor = isUndone ? palette.nsColor(.tertiaryText) : palette.nsColor(.primaryText)
        let summaryColor = isUndone ? palette.nsColor(.tertiaryText) : palette.nsColor(.primaryText)

        let title = NSMutableAttributedString()
        if !row.tool.isEmpty {
            title.append(NSAttributedString(string: row.tool, attributes: [
                .font: bold, .foregroundColor: toolColor, .paragraphStyle: paragraph
            ]))
        }
        if !row.summary.isEmpty {
            var attributes: [NSAttributedString.Key: Any] = [
                .font: font, .foregroundColor: summaryColor, .paragraphStyle: paragraph
            ]
            if isUndone { attributes[.strikethroughStyle] = NSUnderlineStyle.single.rawValue }
            let separator = row.tool.isEmpty ? "" : " "
            title.append(NSAttributedString(string: separator + row.summary, attributes: attributes))
        }
        titleLabel.attributedStringValue = title

        reasonLabel.attributedStringValue = NSAttributedString(string: reasonLabel.stringValue, attributes: [
            .font: font, .foregroundColor: palette.nsColor(.secondaryText), .paragraphStyle: paragraph
        ])

        glyph.font = font
        glyph.color = palette.nsColor(.accent)

        undoneLabel.font = NSFont(descriptor: base.fontDescriptor, size: Self.undoneFontSize) ?? base
        undoneLabel.textColor = palette.nsColor(.tertiaryText)

        failureLabel.font = font
        failureLabel.textColor = palette.nsColor(.danger)
    }

    // MARK: - Actions

    @objc private func undoTapped() {
        guard let onUndo, !hasUndone else { return }
        hasUndone = true
        undoButton.isEnabled = false
        onUndo(message)
    }
}

/// The activity row's glyph: a gear, or a ring that turns once a second while
/// the tool runs.
///
/// A text layer of its own rather than a label, because a layer-backed view's
/// own layer turns about its corner; a sublayer can be told to turn about its
/// middle.
final class ChatActivityGlyphView: NSView {

    private let textLayer = CATextLayer()
    private static let spinKey = "chat-activity.spin"

    var text = "" { didSet { textLayer.string = text } }
    var color: NSColor = .labelColor { didSet { textLayer.foregroundColor = color.cgColor } }
    var font: NSFont = .systemFont(ofSize: 12) {
        didSet {
            textLayer.font = font
            textLayer.fontSize = font.pointSize
            needsLayout = true
        }
    }

    var isSpinning = false {
        didSet {
            guard isSpinning != oldValue else { return }
            applySpin()
        }
    }

    override init(frame frameRect: NSRect) {
        super.init(frame: frameRect)
        wantsLayer = true
        textLayer.alignmentMode = .center
        textLayer.anchorPoint = CGPoint(x: 0.5, y: 0.5)
        textLayer.contentsScale = NSScreen.main?.backingScaleFactor ?? 2
        layer?.addSublayer(textLayer)
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { fatalError() }

    override func layout() {
        super.layout()
        let lineHeight = ceil(font.ascender - font.descender + font.leading)
        textLayer.bounds = CGRect(x: 0, y: 0, width: bounds.width, height: max(lineHeight, 1))
        textLayer.position = CGPoint(x: bounds.midX, y: bounds.midY)
        // A rebuild re-hosts the view, which drops animations from its layers.
        applySpin()
    }

    override func viewDidChangeBackingProperties() {
        super.viewDidChangeBackingProperties()
        textLayer.contentsScale = window?.backingScaleFactor ?? textLayer.contentsScale
    }

    private func applySpin() {
        if isSpinning {
            guard textLayer.animation(forKey: Self.spinKey) == nil else { return }
            let spin = CABasicAnimation(keyPath: "transform.rotation.z")
            spin.fromValue = 0
            spin.toValue = -2 * Double.pi
            spin.duration = 1
            spin.repeatCount = .infinity
            spin.isRemovedOnCompletion = false
            textLayer.add(spin, forKey: Self.spinKey)
        } else {
            textLayer.removeAnimation(forKey: Self.spinKey)
        }
    }
}
