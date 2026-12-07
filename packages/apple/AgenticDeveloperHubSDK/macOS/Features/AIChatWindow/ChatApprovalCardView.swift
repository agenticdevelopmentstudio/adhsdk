import AppKit
import AgenticDeveloperHubSDKCore
import AgenticDeveloperHubSDKCoreUI
import AgenticDeveloperHubSDKCoreMacOS

/// A tool call waiting for the reader's yes or no.
///
/// ```
/// ╭──────────────────────────────────────────────────────╮
/// │ ⚠ Approval needed · update_overrides                 │
/// │ Add override: source = ci, level = error → Full Screen│
/// │ “you asked for CI failures to be full screen…”        │
/// │                                     [Deny] [Approve] │
/// ╰──────────────────────────────────────────────────────╯
/// ```
///
/// Once answered, by anyone, the buttons give way to who answered; once its
/// deadline passes unanswered, to `Expired` — on its own, since a request that
/// timed out in the daemon is not something the reader should still be able to
/// approve. Approve is the prominent button but is never bound to Return:
/// Return belongs to the composer, and a stray one must not approve a change.
///
/// Contract: `cookbook/ai/chat/chat-window/chat-approval-card-view`.
public final class ChatApprovalCardView: NSView {

    private(set) var message: ChatMessage
    private var row: ChatApprovalRow
    private let onApprove: ((ChatMessage) -> Void)?
    private let onDeny: ((ChatMessage) -> Void)?
    private let now: () -> Date
    private let cardWidth: CGFloat

    /// Set when the card's deadline passed while it was still pending here.
    /// The host's next state overrides it.
    private var expiredLocally = false

    /// Set by the first Approve or Deny: one answer is never sent twice.
    private var hasAnswered = false

    /// Bumped whenever the expiry timer is re-armed, so a timer armed for an
    /// earlier state finds itself stale and does nothing.
    private var expiryGeneration = 0

    private let headerLabel = NSTextField(labelWithString: "")
    private let summaryLabel = NSTextField(wrappingLabelWithString: "")
    private let reasonLabel = NSTextField(wrappingLabelWithString: "")
    private let denyButton = NSButton(title: "Deny", target: nil, action: nil)
    private let approveButton = NSButton(title: "Approve", target: nil, action: nil)
    private let buttonRow = NSStackView()
    private let resolvedLabel = NSTextField(labelWithString: "")
    private let footer = NSView()
    private let stack = NSStackView()

    private static let widthFraction: CGFloat = 0.85
    private static let fontSize: CGFloat = 12
    private static let resolvedFontSize: CGFloat = 11
    private static let lineHeightMultiple: CGFloat = 1.5
    private static let verticalPad: CGFloat = 10
    private static let horizontalPad: CGFloat = 12
    private static let buttonGap: CGFloat = 8
    private static let footerGap: CGFloat = 8
    private static let borderAlpha: CGFloat = 0.45
    private static let fillAlpha: CGFloat = 0.06

    /// - Parameters:
    ///   - message: an `.approval` message whose detail is an approval row.
    ///   - offeredWidth: the width the transcript offers; the card takes 85%.
    ///   - onApprove: handed the message when Approve is clicked.
    ///   - onDeny: handed the message when Deny is clicked.
    ///   - now: the clock the deadline is read against.
    public init(
        message: ChatMessage,
        offeredWidth: CGFloat,
        onApprove: ((ChatMessage) -> Void)? = nil,
        onDeny: ((ChatMessage) -> Void)? = nil,
        now: @escaping () -> Date = Date.init
    ) {
        self.message = message
        self.row = Self.approvalRow(of: message)
        self.onApprove = onApprove
        self.onDeny = onDeny
        self.now = now
        self.cardWidth = max(floor(offeredWidth * Self.widthFraction), 120)
        super.init(frame: .zero)
        translatesAutoresizingMaskIntoConstraints = false
        wantsLayer = true
        layer?.cornerRadius = 8
        layer?.borderWidth = 1
        setupSubviews()
        expiredLocally = row.state == .pending && row.expiresAt <= now()
        applyState()
        armExpiry()
        observeTheme { card, palette in card.apply(palette) }
    }

    @available(*, unavailable)
    public required init?(coder: NSCoder) { fatalError() }

    private static func approvalRow(of message: ChatMessage) -> ChatApprovalRow {
        if case .approval(let row) = message.detail { return row }
        // Never reached through the chat view, which draws a row without its
        // detail as a notice. Drawn as already over, so nothing can be approved
        // that the card cannot name.
        return ChatApprovalRow(requestId: UUID(), tool: "", summary: message.text,
                               expiresAt: .distantPast, state: .expired)
    }

    // MARK: - Words

    /// The line that replaces the buttons once the request is over, or nil
    /// while it is still pending. The local user's approver name reads `you`.
    public static func resolvedLine(for state: ChatApprovalRow.State) -> String? {
        func name(_ approver: String) -> String {
            approver == ChatApprovalRow.localApprover ? "you" : approver
        }
        switch state {
        case .pending: return nil
        case .approved(let approver): return "Approved by \(name(approver))"
        case .denied(let approver): return "Denied by \(name(approver))"
        case .expired: return "Expired"
        }
    }

    /// Asks VoiceOver to read `text` politely. Used when a card resolves, since
    /// the buttons the reader was on are gone.
    static func announce(_ text: String) {
        guard let element = NSApp?.mainWindow ?? NSApp?.keyWindow else { return }
        NSAccessibility.post(element: element, notification: .announcementRequested, userInfo: [
            .announcement: text,
            .priority: NSAccessibilityPriorityLevel.medium.rawValue
        ])
    }

    /// The state the card is drawn in: the host's, unless it is still pending
    /// here after its deadline.
    var displayedState: ChatApprovalRow.State {
        expiredLocally && row.state == .pending ? .expired : row.state
    }

    var headerText: String { headerLabel.stringValue }
    var summaryText: String { summaryLabel.stringValue }
    var reasonText: String? { reasonLabel.isHidden ? nil : reasonLabel.stringValue }
    /// The resolved line, or nil while the buttons are shown.
    var resolvedText: String? { resolvedLabel.isHidden ? nil : resolvedLabel.stringValue }
    var approveControl: NSButton { approveButton }
    var denyControl: NSButton { denyButton }
    var areButtonsShown: Bool { !buttonRow.isHidden }

    // MARK: - Updating

    /// Shows the host's newer state for the same request. The host is
    /// authoritative: whatever it sends is shown, a local expiry included.
    func update(message newMessage: ChatMessage) {
        let before = displayedState
        message = newMessage
        row = Self.approvalRow(of: newMessage)
        expiredLocally = row.state == .pending && row.expiresAt <= now()
        hasAnswered = false
        applyState()
        apply(resolvedThemeScope.palette)
        armExpiry()
        announceIfResolved(from: before)
    }

    /// Expires the card if its deadline has passed; otherwise waits again for
    /// what is left of it. Run by the timer, and by tests with their own clock.
    func checkExpiry() {
        guard displayedState == .pending else { return }
        guard row.expiresAt <= now() else {
            armExpiry()
            return
        }
        let before = displayedState
        expiredLocally = true
        applyState()
        apply(resolvedThemeScope.palette)
        announceIfResolved(from: before)
    }

    private func armExpiry() {
        expiryGeneration += 1
        guard displayedState == .pending else { return }
        let generation = expiryGeneration
        let remaining = max(row.expiresAt.timeIntervalSince(now()), 0)
        DispatchQueue.main.asyncAfter(deadline: .now() + remaining) { [weak self] in
            guard let self, self.expiryGeneration == generation else { return }
            self.checkExpiry()
        }
    }

    private func announceIfResolved(from before: ChatApprovalRow.State) {
        guard before == .pending, let line = Self.resolvedLine(for: displayedState) else { return }
        Self.announce(line)
    }

    // MARK: - Build

    private func setupSubviews() {
        for label in [summaryLabel, reasonLabel] {
            label.isSelectable = true
            label.translatesAutoresizingMaskIntoConstraints = false
        }
        let textWidth = cardWidth - Self.horizontalPad * 2
        summaryLabel.preferredMaxLayoutWidth = max(textWidth, 20)
        reasonLabel.preferredMaxLayoutWidth = max(textWidth, 20)
        headerLabel.lineBreakMode = .byTruncatingTail
        headerLabel.translatesAutoresizingMaskIntoConstraints = false

        denyButton.bezelStyle = .push
        denyButton.target = self
        denyButton.action = #selector(denyTapped)
        denyButton.accessibilityID("chat-approval.deny")
        approveButton.bezelStyle = .push
        approveButton.target = self
        approveButton.action = #selector(approveTapped)
        // Deliberately no key equivalent: Return stays with the composer.
        approveButton.keyEquivalent = ""
        approveButton.accessibilityID("chat-approval.approve")

        buttonRow.orientation = .horizontal
        buttonRow.spacing = Self.buttonGap
        buttonRow.addArrangedSubview(denyButton)
        buttonRow.addArrangedSubview(approveButton)
        buttonRow.translatesAutoresizingMaskIntoConstraints = false

        resolvedLabel.alignment = .right
        resolvedLabel.translatesAutoresizingMaskIntoConstraints = false

        footer.translatesAutoresizingMaskIntoConstraints = false
        footer.addSubview(buttonRow)
        footer.addSubview(resolvedLabel)

        stack.orientation = .vertical
        stack.alignment = .leading
        stack.spacing = 0
        stack.detachesHiddenViews = true
        stack.edgeInsets = NSEdgeInsets(top: Self.verticalPad, left: Self.horizontalPad,
                                        bottom: Self.verticalPad, right: Self.horizontalPad)
        stack.translatesAutoresizingMaskIntoConstraints = false
        for view in [headerLabel, summaryLabel, reasonLabel, footer] {
            stack.addArrangedSubview(view)
        }
        addSubview(stack)

        let inner = -Self.horizontalPad * 2
        NSLayoutConstraint.activate([
            widthAnchor.constraint(equalToConstant: cardWidth),
            stack.topAnchor.constraint(equalTo: topAnchor),
            stack.leadingAnchor.constraint(equalTo: leadingAnchor),
            stack.trailingAnchor.constraint(equalTo: trailingAnchor),
            stack.bottomAnchor.constraint(equalTo: bottomAnchor),
            footer.widthAnchor.constraint(equalTo: stack.widthAnchor, constant: inner),
            headerLabel.widthAnchor.constraint(lessThanOrEqualTo: stack.widthAnchor, constant: inner),

            buttonRow.trailingAnchor.constraint(equalTo: footer.trailingAnchor),
            buttonRow.topAnchor.constraint(equalTo: footer.topAnchor),
            buttonRow.bottomAnchor.constraint(lessThanOrEqualTo: footer.bottomAnchor),
            resolvedLabel.trailingAnchor.constraint(equalTo: footer.trailingAnchor),
            resolvedLabel.leadingAnchor.constraint(greaterThanOrEqualTo: footer.leadingAnchor),
            resolvedLabel.topAnchor.constraint(equalTo: footer.topAnchor),
            resolvedLabel.bottomAnchor.constraint(lessThanOrEqualTo: footer.bottomAnchor)
        ])
        // The footer is as tall as whichever of the two is showing.
        footerHeight = footer.heightAnchor.constraint(equalToConstant: 0)
        footerHeight?.isActive = true
    }

    private var footerHeight: NSLayoutConstraint?

    /// Re-measures the wrapping labels against the widths they were given.
    public override func layout() {
        super.layout()
        var changed = false
        for label in [summaryLabel, reasonLabel] where !label.isHidden {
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
        headerLabel.stringValue = row.tool.isEmpty
            ? "⚠ Approval needed"
            : "⚠ Approval needed · \(row.tool)"
        summaryLabel.stringValue = row.summary
        summaryLabel.isHidden = row.summary.isEmpty
        reasonLabel.stringValue = reason.map { "“\($0)”" } ?? ""
        reasonLabel.isHidden = reason == nil
        // The gap above the footer follows whichever text line is last shown;
        // the lines themselves sit flush, spaced by their own line height.
        let lastLine: NSView = reason != nil ? reasonLabel : (row.summary.isEmpty ? headerLabel : summaryLabel)
        for line in [headerLabel, summaryLabel, reasonLabel] {
            stack.setCustomSpacing(line === lastLine ? Self.footerGap : 0, after: line)
        }

        let resolved = Self.resolvedLine(for: displayedState)
        buttonRow.isHidden = resolved != nil
        resolvedLabel.isHidden = resolved == nil
        resolvedLabel.stringValue = resolved ?? ""
        denyButton.isEnabled = resolved == nil && onDeny != nil && !hasAnswered
        approveButton.isEnabled = resolved == nil && onApprove != nil && !hasAnswered
        denyButton.setAccessibilityLabel(row.tool.isEmpty ? "Deny" : "Deny \(row.tool)")
        approveButton.setAccessibilityLabel(row.tool.isEmpty ? "Approve" : "Approve \(row.tool)")

        setAccessibilityElement(true)
        setAccessibilityRole(.group)
        setAccessibilityLabel(accessibilityText(resolved: resolved))
        updateFooterHeight()
    }

    private func updateFooterHeight() {
        let shown: NSView = buttonRow.isHidden ? resolvedLabel : buttonRow
        footerHeight?.constant = ceil(shown.fittingSize.height)
    }

    private func accessibilityText(resolved: String?) -> String {
        var sentences = [row.tool.isEmpty ? "Approval needed" : "Approval needed, \(row.tool)"]
        if !row.summary.isEmpty { sentences.append(row.summary) }
        if let reason { sentences.append(reason) }
        if let resolved { sentences.append(resolved) }
        return sentences.map { "\($0)." }.joined(separator: " ")
    }

    // MARK: - Theme

    private func apply(_ palette: SemanticPalette) {
        let warning = palette.nsColor(.warning)
        layer?.backgroundColor = warning.withAlphaComponent(Self.fillAlpha).cgColor
        layer?.borderColor = warning.withAlphaComponent(Self.borderAlpha).cgColor

        let base = AIChatBubbleView.bodyFont(for: palette)
        let font = NSFont(descriptor: base.fontDescriptor, size: Self.fontSize) ?? base
        let semibold = NSFontManager.shared.convert(font, toHaveTrait: .boldFontMask)
        let paragraph = NSMutableParagraphStyle()
        paragraph.lineHeightMultiple = Self.lineHeightMultiple

        headerLabel.attributedStringValue = NSAttributedString(string: headerLabel.stringValue, attributes: [
            .font: semibold, .foregroundColor: warning, .paragraphStyle: paragraph
        ])
        summaryLabel.attributedStringValue = NSAttributedString(string: summaryLabel.stringValue, attributes: [
            .font: font, .foregroundColor: palette.nsColor(.primaryText), .paragraphStyle: paragraph
        ])
        reasonLabel.attributedStringValue = NSAttributedString(string: reasonLabel.stringValue, attributes: [
            .font: font, .foregroundColor: palette.nsColor(.secondaryText), .paragraphStyle: paragraph
        ])

        // The prominent button: an accent fill. Deny keeps the system's own.
        approveButton.bezelColor = palette.nsColor(.accent)

        resolvedLabel.font = NSFont(descriptor: base.fontDescriptor, size: Self.resolvedFontSize) ?? base
        resolvedLabel.textColor = palette.nsColor(.secondaryText)
        updateFooterHeight()
    }

    // MARK: - Actions

    @objc private func approveTapped() {
        guard let onApprove else { return }
        answer { onApprove(self.message) }
    }

    @objc private func denyTapped() {
        guard let onDeny else { return }
        answer { onDeny(self.message) }
    }

    private func answer(_ send: () -> Void) {
        guard !hasAnswered, displayedState == .pending else { return }
        hasAnswered = true
        approveButton.isEnabled = false
        denyButton.isEnabled = false
        send()
    }
}
