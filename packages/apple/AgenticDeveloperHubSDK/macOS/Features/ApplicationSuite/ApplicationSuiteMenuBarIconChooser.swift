import AppKit

/// The `Menu bar icon` chooser: one button per icon the host declares, in
/// declared order, each showing the icon over its name. The chosen icon's
/// button has a border and no other button has one. Clicking a button
/// chooses its icon. Disabled (dimmed), it keeps its choice.
@MainActor
public final class ApplicationSuiteMenuBarIconChooser: NSView {

    /// The prefix of each button's identifier: `<prefix>.<icon id>`.
    public static let identifierPrefix = "settings.general.menu-bar-icon"

    /// The border the chosen button carries.
    static let borderWidth: CGFloat = 2

    /// The icons, in the buttons' order.
    public let icons: [ApplicationSuiteMenuBarIcon]

    /// The buttons, one per icon, in order.
    public private(set) var buttons: [NSButton] = []

    /// The chosen icon's id.
    public private(set) var chosenID: String

    /// Called with an icon's id when its button is clicked.
    public var onChoose: ((String) -> Void)?

    public init(icons: [ApplicationSuiteMenuBarIcon], chosenID: String) {
        self.icons = icons
        self.chosenID = chosenID
        super.init(frame: .zero)
        translatesAutoresizingMaskIntoConstraints = false
        buttons = icons.enumerated().map { index, icon in makeButton(icon, tag: index) }
        let stack = NSStackView(views: buttons)
        stack.orientation = .horizontal
        stack.spacing = 8
        stack.translatesAutoresizingMaskIntoConstraints = false
        addSubview(stack)
        NSLayoutConstraint.activate([
            stack.topAnchor.constraint(equalTo: topAnchor),
            stack.leadingAnchor.constraint(equalTo: leadingAnchor),
            stack.trailingAnchor.constraint(equalTo: trailingAnchor),
            stack.bottomAnchor.constraint(equalTo: bottomAnchor)
        ])
        setAccessibilityElement(true)
        setAccessibilityRole(.group)
        setAccessibilityLabel("Menu bar icon")
        setAccessibilityIdentifier(Self.identifierPrefix)
        showChoice()
    }

    @available(*, unavailable)
    public required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    /// Shows `id` as the chosen icon (a change made elsewhere).
    public func setChosenID(_ id: String) {
        chosenID = id
        showChoice()
    }

    /// Enables or dims every button; the choice is kept either way.
    public var isEnabled: Bool = true {
        didSet {
            buttons.forEach { $0.isEnabled = isEnabled }
            alphaValue = isEnabled ? 1 : 0.5
        }
    }

    /// Whether `button` carries the chosen border.
    public static func hasBorder(_ button: NSButton) -> Bool {
        (button.layer?.borderWidth ?? 0) > 0
    }

    /// The button for the icon with this id.
    public func button(forIconID id: String) -> NSButton? {
        icons.firstIndex { $0.id == id }.map { buttons[$0] }
    }

    private func makeButton(_ icon: ApplicationSuiteMenuBarIcon, tag: Int) -> NSButton {
        let button = NSButton(
            title: icon.name, image: icon.statusItemImage, target: self, action: #selector(choose(_:)))
        button.tag = tag
        button.imagePosition = .imageAbove
        button.isBordered = false
        button.wantsLayer = true
        button.layer?.cornerRadius = 6
        button.setButtonType(.momentaryChange)
        button.setAccessibilityIdentifier("\(Self.identifierPrefix).\(icon.id)")
        button.setAccessibilityLabel(icon.name)
        button.translatesAutoresizingMaskIntoConstraints = false
        NSLayoutConstraint.activate([
            button.widthAnchor.constraint(greaterThanOrEqualToConstant: 84),
            button.heightAnchor.constraint(greaterThanOrEqualToConstant: 48)
        ])
        return button
    }

    @objc private func choose(_ sender: NSButton) {
        guard icons.indices.contains(sender.tag) else { return }
        let id = icons[sender.tag].id
        setChosenID(id)
        onChoose?(id)
    }

    private func showChoice() {
        for (index, button) in buttons.enumerated() {
            let chosen = icons[index].id == chosenID
            button.layer?.borderWidth = chosen ? Self.borderWidth : 0
            button.layer?.borderColor = chosen ? NSColor.controlAccentColor.cgColor : nil
            button.setAccessibilityValue(chosen ? "selected" : nil)
        }
    }
}
