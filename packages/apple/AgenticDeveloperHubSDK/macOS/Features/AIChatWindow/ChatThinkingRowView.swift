import AppKit
import AgenticDeveloperHubSDKCore
import AgenticDeveloperHubSDKCoreUI
import AgenticDeveloperHubSDKCoreMacOS

/// The model's reasoning, as one disclosure line over the text it thought.
///
/// ```
/// ▾  Thinking…
/// ┃ the user wants build failures on main to be urgent, so…
///
/// ▸  Thought for 3 s
/// ```
///
/// No bubble: reasoning is the model talking to itself, and a fill would put it
/// on the same footing as what it said to the reader. It opens while it is
/// still arriving, closes itself once it has finished, and from the first time
/// the reader opens or closes it, keeps the reader's choice. The host is told of
/// every toggle so it can hand the choice back when it rebuilds the row.
///
/// Contract: `cookbook/ai/chat/chat-window/chat-thinking-row-view`.
public final class ChatThinkingRowView: NSView {

    /// What the row is showing now. Replaced in place by ``update(message:)``.
    private(set) var message: ChatMessage

    /// Whether the body is open.
    private(set) var isExpanded: Bool

    /// Set by the first toggle, and by a state the host handed in: from then on
    /// nothing but the reader opens or closes the row.
    private var readerHasToggled: Bool

    private let onToggle: ((String, Bool) -> Void)?
    private let rowWidth: CGFloat

    private let disclosureButton = NSButton()
    private let bodyContainer = NSView()
    private let rule = NSView()
    private let bodyLabel = NSTextField(wrappingLabelWithString: "")
    private let stack = NSStackView()

    private static let widthFraction: CGFloat = 0.85
    private static let fontSize: CGFloat = 12
    private static let ruleWidth: CGFloat = 2
    private static let ruleLeadingMargin: CGFloat = 4
    private static let ruleToText: CGFloat = 10
    private static let bodyVerticalPad: CGFloat = 4
    private static let disclosureGap: CGFloat = 4

    /// - Parameters:
    ///   - message: a `.thinking` message; its detail's duration says whether
    ///     the reasoning is still arriving.
    ///   - offeredWidth: the width the transcript offers the row; the row takes
    ///     85% of it.
    ///   - initialExpanded: the reader's earlier choice, kept by the host across
    ///     a rebuild. Nil when the reader has not chosen.
    ///   - onToggle: told the row's id and its new state on every reader toggle.
    public init(
        message: ChatMessage,
        offeredWidth: CGFloat,
        initialExpanded: Bool? = nil,
        onToggle: ((String, Bool) -> Void)? = nil
    ) {
        self.message = message
        self.onToggle = onToggle
        self.rowWidth = max(floor(offeredWidth * Self.widthFraction), 40)
        self.readerHasToggled = initialExpanded != nil
        self.isExpanded = initialExpanded ?? (Self.duration(of: message) == nil)
        super.init(frame: .zero)
        translatesAutoresizingMaskIntoConstraints = false
        setupSubviews()
        applyState()
        observeTheme { row, palette in row.apply(palette) }
    }

    @available(*, unavailable)
    public required init?(coder: NSCoder) { fatalError() }

    // MARK: - Labels

    /// The disclosure line's words: `Thinking…` while the reasoning is still
    /// arriving, `Thought for N s` once it has finished. N is rounded to the
    /// nearest second and never below 1; a duration that is negative or not a
    /// number counts as none at all, so it reads 1.
    public static func label(durationSeconds: Double?) -> String {
        guard let durationSeconds else { return "Thinking…" }
        let usable = durationSeconds.isFinite ? max(durationSeconds, 0) : 0
        return "Thought for \(max(1, Int(usable.rounded()))) s"
    }

    private static func duration(of message: ChatMessage) -> Double? {
        if case .thinking(let duration) = message.detail { return duration }
        return nil
    }

    /// The disclosure line as drawn, chevron included.
    var disclosureTitle: String {
        "\(isExpanded ? "▾" : "▸")  \(Self.label(durationSeconds: Self.duration(of: message)))"
    }

    /// Whether any part of the body is on screen.
    var isBodyShown: Bool { !bodyContainer.isHidden }

    /// The reasoning text the body holds.
    var bodyText: String { bodyLabel.stringValue }

    // MARK: - Updating

    /// Shows a newer version of the same row without rebuilding it: more text,
    /// or the duration that says it finished. Finishing closes the row unless
    /// the reader has chosen otherwise; growing text never moves it.
    func update(message newMessage: ChatMessage) {
        let wasStreaming = Self.duration(of: message) == nil
        message = newMessage
        if wasStreaming, Self.duration(of: newMessage) != nil, !readerHasToggled {
            isExpanded = false
        }
        applyState()
        apply(resolvedThemeScope.palette)
    }

    // MARK: - Build

    private func setupSubviews() {
        disclosureButton.isBordered = false
        disclosureButton.setButtonType(.momentaryChange)
        disclosureButton.alignment = .left
        disclosureButton.target = self
        disclosureButton.action = #selector(disclosureTapped)
        disclosureButton.accessibilityID("chat-thinking.toggle")
        disclosureButton.translatesAutoresizingMaskIntoConstraints = false

        rule.wantsLayer = true
        rule.translatesAutoresizingMaskIntoConstraints = false

        bodyLabel.isSelectable = true
        bodyLabel.drawsBackground = false
        bodyLabel.isBordered = false
        bodyLabel.translatesAutoresizingMaskIntoConstraints = false
        let textWidth = rowWidth - Self.ruleLeadingMargin - Self.ruleWidth - Self.ruleToText
        bodyLabel.preferredMaxLayoutWidth = max(textWidth, 20)

        bodyContainer.translatesAutoresizingMaskIntoConstraints = false
        bodyContainer.addSubview(rule)
        bodyContainer.addSubview(bodyLabel)

        stack.orientation = .vertical
        stack.alignment = .leading
        stack.spacing = Self.disclosureGap
        stack.detachesHiddenViews = true
        stack.translatesAutoresizingMaskIntoConstraints = false
        stack.addArrangedSubview(disclosureButton)
        stack.addArrangedSubview(bodyContainer)
        addSubview(stack)

        NSLayoutConstraint.activate([
            widthAnchor.constraint(equalToConstant: rowWidth),
            stack.topAnchor.constraint(equalTo: topAnchor),
            stack.leadingAnchor.constraint(equalTo: leadingAnchor),
            stack.trailingAnchor.constraint(equalTo: trailingAnchor),
            stack.bottomAnchor.constraint(equalTo: bottomAnchor),
            bodyContainer.widthAnchor.constraint(equalTo: stack.widthAnchor),
            disclosureButton.widthAnchor.constraint(lessThanOrEqualTo: stack.widthAnchor),

            rule.leadingAnchor.constraint(equalTo: bodyContainer.leadingAnchor,
                                          constant: Self.ruleLeadingMargin),
            rule.widthAnchor.constraint(equalToConstant: Self.ruleWidth),
            rule.topAnchor.constraint(equalTo: bodyContainer.topAnchor),
            rule.bottomAnchor.constraint(equalTo: bodyContainer.bottomAnchor),

            bodyLabel.leadingAnchor.constraint(equalTo: rule.trailingAnchor, constant: Self.ruleToText),
            bodyLabel.trailingAnchor.constraint(lessThanOrEqualTo: bodyContainer.trailingAnchor),
            bodyLabel.topAnchor.constraint(equalTo: bodyContainer.topAnchor,
                                           constant: Self.bodyVerticalPad),
            bodyLabel.bottomAnchor.constraint(equalTo: bodyContainer.bottomAnchor,
                                              constant: -Self.bodyVerticalPad)
        ])
    }

    /// Re-measures the body against the width it was actually given — the
    /// same recipe ``ChatTranscriptRowView`` uses for its failure reason.
    public override func layout() {
        super.layout()
        let width = bodyLabel.frame.width
        guard width > 0, bodyLabel.preferredMaxLayoutWidth != width else { return }
        bodyLabel.preferredMaxLayoutWidth = width
        bodyLabel.invalidateIntrinsicContentSize()
    }

    /// The parts of the row that follow from its state rather than its theme.
    private func applyState() {
        bodyLabel.stringValue = message.text
        // An empty body is no body: no rule and no padding to frame nothing.
        bodyContainer.isHidden = !isExpanded || message.text.isEmpty
        disclosureButton.setAccessibilityLabel(Self.label(durationSeconds: Self.duration(of: message)))
        disclosureButton.setAccessibilityValue(isExpanded ? "expanded" : "collapsed")
    }

    // MARK: - Theme

    private func apply(_ palette: SemanticPalette) {
        let base = AIChatBubbleView.bodyFont(for: palette)
        let font = NSFont(descriptor: base.fontDescriptor, size: Self.fontSize) ?? base
        disclosureButton.attributedTitle = NSAttributedString(
            string: disclosureTitle,
            attributes: [.font: font, .foregroundColor: palette.nsColor(.tertiaryText)])

        let italic = NSFontManager.shared.convert(font, toHaveTrait: .italicFontMask)
        var attributes: [NSAttributedString.Key: Any] = [
            .font: italic, .foregroundColor: palette.nsColor(.secondaryText)
        ]
        // A face with no italic of its own is slanted instead: the body still
        // reads as an aside rather than as something said.
        if !NSFontManager.shared.traits(of: italic).contains(.italicFontMask) {
            attributes[.obliqueness] = 0.15
        }
        bodyLabel.attributedStringValue = NSAttributedString(string: message.text, attributes: attributes)
        rule.layer?.backgroundColor = palette.nsColor(.border).cgColor
    }

    // MARK: - Actions

    @objc private func disclosureTapped() {
        isExpanded.toggle()
        readerHasToggled = true
        applyState()
        apply(resolvedThemeScope.palette)
        onToggle?(message.id, isExpanded)
    }
}
