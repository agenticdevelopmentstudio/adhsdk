import AppKit
import AgenticDeveloperHubSDKCore
import AgenticDeveloperHubSDKCoreUI
import AgenticDeveloperHubSDKCoreMacOS

/// What an empty chat says before anything has been said: one line about what
/// the other side is for, and a few things to say to it.
///
/// The host's words, not the view's: what a chat is good for depends entirely
/// on who is on the other end.
public struct ChatEmptyState: Sendable, Equatable {
    public var message: String
    public var suggestions: [String]

    public init(message: String, suggestions: [String] = []) {
        self.message = message
        self.suggestions = suggestions
    }
}

/// ``ChatEmptyState`` drawn: the message centered, the suggestions as chips
/// stacked under it. A chip click hands its text to `onSuggestion`.
final class ChatEmptyStateView: NSView {

    let state: ChatEmptyState
    private let onSuggestion: (String) -> Void
    private let messageLabel = NSTextField(wrappingLabelWithString: "")
    private(set) var chips: [ChatSuggestionChip] = []
    private let stack = NSStackView()
    private let maxContentWidth: CGFloat

    private static let messageFontSize: CGFloat = 13
    private static let lineHeightMultiple: CGFloat = 1.6
    private static let chipFontSize: CGFloat = 12
    private static let messageToChips: CGFloat = 12
    private static let chipGap: CGFloat = 6
    private static let widthFraction: CGFloat = 0.8

    /// - Parameters:
    ///   - visibleWidth: the transcript's visible width; the message wraps
    ///     within 80% of it.
    init(state: ChatEmptyState, visibleWidth: CGFloat, onSuggestion: @escaping (String) -> Void) {
        self.state = state
        self.onSuggestion = onSuggestion
        self.maxContentWidth = max(floor(visibleWidth * Self.widthFraction), 80)
        super.init(frame: .zero)
        translatesAutoresizingMaskIntoConstraints = false
        accessibilityID("ai-chat.empty-state")
        setAccessibilityElement(true)
        setAccessibilityRole(.group)
        setAccessibilityLabel(state.message)

        messageLabel.alignment = .center
        messageLabel.isSelectable = false
        messageLabel.preferredMaxLayoutWidth = maxContentWidth
        messageLabel.translatesAutoresizingMaskIntoConstraints = false

        stack.orientation = .vertical
        stack.alignment = .centerX
        stack.spacing = Self.chipGap
        stack.translatesAutoresizingMaskIntoConstraints = false
        stack.addArrangedSubview(messageLabel)
        stack.setCustomSpacing(Self.messageToChips, after: messageLabel)
        for (index, suggestion) in state.suggestions.enumerated() {
            let chip = ChatSuggestionChip(text: suggestion)
            chip.target = self
            chip.action = #selector(chipTapped(_:))
            chip.tag = index
            chip.accessibilityID("ai-chat.suggestion.\(index)")
            chip.translatesAutoresizingMaskIntoConstraints = false
            stack.addArrangedSubview(chip)
            chip.widthAnchor.constraint(lessThanOrEqualToConstant: maxContentWidth).isActive = true
            chips.append(chip)
        }
        addSubview(stack)
        NSLayoutConstraint.activate([
            stack.topAnchor.constraint(equalTo: topAnchor),
            stack.bottomAnchor.constraint(equalTo: bottomAnchor),
            stack.centerXAnchor.constraint(equalTo: centerXAnchor),
            stack.leadingAnchor.constraint(greaterThanOrEqualTo: leadingAnchor),
            stack.trailingAnchor.constraint(lessThanOrEqualTo: trailingAnchor),
            messageLabel.widthAnchor.constraint(lessThanOrEqualToConstant: maxContentWidth)
        ])
        observeTheme { view, palette in view.apply(palette) }
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { fatalError() }

    var messageText: String { messageLabel.stringValue }

    /// Lights or greys every chip at once — they all send the same way.
    func setChipsEnabled(_ enabled: Bool) {
        chips.forEach { $0.isEnabled = enabled }
    }

    private func apply(_ palette: SemanticPalette) {
        let base = AIChatBubbleView.bodyFont(for: palette)
        let paragraph = NSMutableParagraphStyle()
        paragraph.alignment = .center
        paragraph.lineHeightMultiple = Self.lineHeightMultiple
        messageLabel.attributedStringValue = NSAttributedString(string: state.message, attributes: [
            .font: NSFont(descriptor: base.fontDescriptor, size: Self.messageFontSize) ?? base,
            .foregroundColor: palette.nsColor(.secondaryText),
            .paragraphStyle: paragraph
        ])
        let chipFont = NSFont(descriptor: base.fontDescriptor, size: Self.chipFontSize) ?? base
        for chip in chips {
            chip.apply(font: chipFont, text: palette.nsColor(.primaryText), border: palette.nsColor(.border))
        }
    }

    @objc private func chipTapped(_ sender: NSButton) {
        guard sender.isEnabled, state.suggestions.indices.contains(sender.tag) else { return }
        onSuggestion(state.suggestions[sender.tag])
    }
}

/// One suggestion: a single-line pill with a hairline border.
final class ChatSuggestionChip: NSButton {

    let text: String
    private static let verticalPad: CGFloat = 4
    private static let horizontalPad: CGFloat = 12
    private static let cornerRadius: CGFloat = 14

    init(text: String) {
        self.text = text
        super.init(frame: .zero)
        title = text
        isBordered = false
        setButtonType(.momentaryChange)
        lineBreakMode = .byTruncatingTail
        cell?.truncatesLastVisibleLine = true
        toolTip = text
        setAccessibilityLabel(text)
        wantsLayer = true
        layer?.cornerRadius = Self.cornerRadius
        layer?.borderWidth = 1
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { fatalError() }

    override var intrinsicContentSize: NSSize {
        let size = super.intrinsicContentSize
        return NSSize(width: size.width + Self.horizontalPad * 2,
                      height: size.height + Self.verticalPad * 2)
    }

    func apply(font: NSFont, text color: NSColor, border: NSColor) {
        let paragraph = NSMutableParagraphStyle()
        paragraph.alignment = .center
        paragraph.lineBreakMode = .byTruncatingTail
        attributedTitle = NSAttributedString(string: text, attributes: [
            .font: font, .foregroundColor: color, .paragraphStyle: paragraph
        ])
        layer?.borderColor = border.cgColor
        invalidateIntrinsicContentSize()
    }
}
