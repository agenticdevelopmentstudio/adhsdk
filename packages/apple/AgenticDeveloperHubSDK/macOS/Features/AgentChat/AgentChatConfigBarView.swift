// macOS/Features/AgentChat/AgentChatConfigBarView.swift
import AppKit
import AgenticDeveloperHubSDKCore
import AgenticDeveloperHubSDKCoreUI
import AgenticDeveloperHubSDKCoreMacOS

/// The strip above the chat transcript:
///
/// ```
/// Model: Default · Claude Opus 5.5            [New Session] [Choose Model…]
/// ```
///
/// It shows what it is told and reports its two buttons; the controller owns
/// the agent, the registry and every request.
///
/// Recipe: `cookbook/ai/agents/agent-chat-window`.
@MainActor
public final class AgentChatConfigBarView: NSView {

    public var onNewSession: (() -> Void)?
    public var onChooseModel: ((NSButton) -> Void)?

    let modelLabel = NSTextField(labelWithString: AgentChatModelText.unknown.barText)
    let newSessionButton = NSButton(title: AgentChatStrings.newSession, target: nil, action: nil)
    let chooseModelButton = NSButton(title: AgentChatStrings.chooseModel, target: nil, action: nil)
    private var themeObserver: ThemePaletteObserver?

    public override init(frame frameRect: NSRect) {
        super.init(frame: frameRect)
        translatesAutoresizingMaskIntoConstraints = false
        modelLabel.lineBreakMode = .byTruncatingTail
        modelLabel.setContentCompressionResistancePriority(.defaultLow, for: .horizontal)
        modelLabel.setAccessibilityIdentifier("agent-chat.model")
        for (button, identifier, action) in [
            (newSessionButton, "agent-chat.new-session", #selector(newSession(_:))),
            (chooseModelButton, "agent-chat.choose-model", #selector(chooseModel(_:)))
        ] {
            button.bezelStyle = .push
            button.controlSize = .small
            button.target = self
            button.action = action
            button.setAccessibilityIdentifier(identifier)
        }
        chooseModelButton.isEnabled = false
        let spacer = NSView()
        spacer.setContentHuggingPriority(.defaultLow, for: .horizontal)
        let row = NSStackView(views: [modelLabel, spacer, newSessionButton, chooseModelButton])
        row.orientation = .horizontal
        row.spacing = 8
        row.translatesAutoresizingMaskIntoConstraints = false
        addSubview(row)
        NSLayoutConstraint.activate([
            row.leadingAnchor.constraint(equalTo: leadingAnchor, constant: 12),
            row.trailingAnchor.constraint(equalTo: trailingAnchor, constant: -12),
            row.topAnchor.constraint(equalTo: topAnchor, constant: 6),
            row.bottomAnchor.constraint(equalTo: bottomAnchor, constant: -6)
        ])
        themeObserver = ThemePaletteObserver(host: self) { [weak self] palette in
            guard let self else { return }
            modelLabel.font = palette.font(.caption)
            modelLabel.textColor = palette.nsColor(.secondaryText)
            newSessionButton.font = palette.font(.button)
            chooseModelButton.font = palette.font(.button)
        }
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { fatalError("init(coder:) has not been implemented") }

    /// Shows `text`; Choose Model… is enabled only once the model is known.
    public func show(_ text: AgentChatModelText) {
        modelLabel.stringValue = text.barText
        modelLabel.toolTip = text.barText
        chooseModelButton.isEnabled = text != .unknown
    }

    /// Whether New Session can be pressed; off while a create runs.
    public var isNewSessionEnabled: Bool {
        get { newSessionButton.isEnabled }
        set { newSessionButton.isEnabled = newValue }
    }

    @objc private func newSession(_ sender: NSButton) { onNewSession?() }

    @objc private func chooseModel(_ sender: NSButton) { onChooseModel?(sender) }
}
