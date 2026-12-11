import AppKit
import Combine
import AgenticDeveloperHubSDKCore
import AgenticDeveloperHubSDKCoreMacOS
import AgenticDeveloperHubSDKDatabase

/// A floating panel view that shows all discoverable windows grouped by app.
/// Opens immediately with a spinner while window enumeration runs asynchronously.
public final class WindowDiscoveryView: NSView {
    private let viewModel: WindowDiscoveryViewModel
    private var cancellables = Set<AnyCancellable>()

    private let headerView = NSView()
    private let contentContainer = NSView()

    public init(viewModel: WindowDiscoveryViewModel) {
        self.viewModel = viewModel
        super.init(frame: NSRect(x: 0, y: 0, width: 380, height: 420))
        setupViews()
        bindViewModel()
        viewModel.discoverWindows()
    }

    @available(*, unavailable)
    public required init?(coder: NSCoder) { fatalError() }

    private func setupViews() {
        // Header
        let titleLabel = ThemedLabel(string: "Select Window", role: .primaryText, textRole: .heading)
        titleLabel.translatesAutoresizingMaskIntoConstraints = false

        let projectBadge = NSTextField(labelWithString: viewModel.session.projectName)
        projectBadge.wantsLayer = true
        projectBadge.layer?.cornerRadius = 4
        projectBadge.translatesAutoresizingMaskIntoConstraints = false
        projectBadge.observeTheme { view, palette in
            view.font = palette.font(.caption)
            view.textColor = palette.nsColor(.secondaryText)
            // A hand-rolled "subtle raised surface" fill — one step up from the
            // header it sits in.
            view.layer?.backgroundColor = palette.nsColor(.elevatedSurface).cgColor
        }

        headerView.translatesAutoresizingMaskIntoConstraints = false
        headerView.addSubview(titleLabel)
        headerView.addSubview(projectBadge)
        NSLayoutConstraint.activate([
            headerView.heightAnchor.constraint(equalToConstant: 36),
            titleLabel.leadingAnchor.constraint(equalTo: headerView.leadingAnchor, constant: 12),
            titleLabel.centerYAnchor.constraint(equalTo: headerView.centerYAnchor),
            projectBadge.trailingAnchor.constraint(equalTo: headerView.trailingAnchor, constant: -12),
            projectBadge.centerYAnchor.constraint(equalTo: headerView.centerYAnchor)
        ])

        let divider = ThemedSeparatorView(role: .divider)
        divider.translatesAutoresizingMaskIntoConstraints = false

        contentContainer.translatesAutoresizingMaskIntoConstraints = false

        addSubview(headerView)
        addSubview(divider)
        addSubview(contentContainer)

        NSLayoutConstraint.activate([
            headerView.topAnchor.constraint(equalTo: topAnchor),
            headerView.leadingAnchor.constraint(equalTo: leadingAnchor),
            headerView.trailingAnchor.constraint(equalTo: trailingAnchor),

            divider.topAnchor.constraint(equalTo: headerView.bottomAnchor),
            divider.leadingAnchor.constraint(equalTo: leadingAnchor),
            divider.trailingAnchor.constraint(equalTo: trailingAnchor),

            contentContainer.topAnchor.constraint(equalTo: divider.bottomAnchor),
            contentContainer.leadingAnchor.constraint(equalTo: leadingAnchor),
            contentContainer.trailingAnchor.constraint(equalTo: trailingAnchor),
            contentContainer.bottomAnchor.constraint(equalTo: bottomAnchor)
        ])
    }

    private func bindViewModel() {
        viewModel.$isLoading
            .combineLatest(viewModel.$accessibilityDenied, viewModel.$apps)
            .receive(on: DispatchQueue.main)
            .sink { [weak self] isLoading, denied, apps in
                self?.updateContent(isLoading: isLoading, denied: denied, apps: apps)
            }
            .store(in: &cancellables)
    }

    private func updateContent(isLoading: Bool, denied: Bool, apps: [DiscoveredApp]) {
        contentContainer.subviews.forEach { $0.removeFromSuperview() }

        if isLoading {
            showCenteredState(icon: nil, showSpinner: true, title: "Discovering windows\u{2026}")
        } else if denied {
            showAccessibilityDenied()
        } else if apps.isEmpty {
            showCenteredState(
                icon: NSImage(systemSymbolName: "macwindow.badge.plus", accessibilityDescription: nil),
                showSpinner: false,
                title: "No windows found"
            )
        } else {
            showWindowList(apps: apps)
        }
    }

    private func showCenteredState(icon: NSImage?, showSpinner: Bool, title: String) {
        let stack = NSStackView()
        stack.orientation = .vertical
        stack.spacing = 12
        stack.alignment = .centerX
        stack.translatesAutoresizingMaskIntoConstraints = false

        if showSpinner {
            let spinner = NSProgressIndicator()
            spinner.style = .spinning
            spinner.controlSize = .regular
            spinner.startAnimation(nil)
            stack.addArrangedSubview(spinner)
        }

        if let icon {
            let imageView = NSImageView()
            imageView.image = icon
            imageView.symbolConfiguration = .init(pointSize: 24, weight: .regular)
            imageView.observeTheme { view, palette in
                view.contentTintColor = palette.nsColor(.secondaryText)
            }
            stack.addArrangedSubview(imageView)
        }

        let label = ThemedLabel(string: title, role: .secondaryText, textRole: .caption)
        stack.addArrangedSubview(label)

        contentContainer.addSubview(stack)
        NSLayoutConstraint.activate([
            stack.centerXAnchor.constraint(equalTo: contentContainer.centerXAnchor),
            stack.centerYAnchor.constraint(equalTo: contentContainer.centerYAnchor)
        ])
    }

    private func showAccessibilityDenied() {
        let stack = NSStackView()
        stack.orientation = .vertical
        stack.spacing = 12
        stack.alignment = .centerX
        stack.translatesAutoresizingMaskIntoConstraints = false

        let icon = NSImageView()
        icon.image = NSImage(systemSymbolName: "lock.shield", accessibilityDescription: nil)
        icon.symbolConfiguration = .init(pointSize: 24, weight: .regular)
        icon.observeTheme { view, palette in
            view.contentTintColor = palette.nsColor(.warning)
        }

        let title = ThemedLabel(string: "Accessibility Access Required", role: .primaryText, textRole: .heading)

        let desc = NSTextField(
            wrappingLabelWithString: "Grant \(AppStorageLocation.displayName) Accessibility access "
                + "to discover and activate windows."
        )
        desc.observeTheme { view, palette in
            view.font = palette.font(.caption)
            view.textColor = palette.nsColor(.secondaryText)
        }
        desc.alignment = .center
        desc.translatesAutoresizingMaskIntoConstraints = false
        desc.widthAnchor.constraint(lessThanOrEqualToConstant: 260).isActive = true

        let button = NSButton(title: "Open System Settings", target: self, action: #selector(openAccessibilitySettings))
        button.bezelStyle = .rounded
        button.controlSize = .small
        button.setAccessibilityIdentifier("window-discovery.open-accessibility-settings")

        stack.addArrangedSubview(icon)
        stack.addArrangedSubview(title)
        stack.addArrangedSubview(desc)
        stack.addArrangedSubview(button)

        contentContainer.addSubview(stack)
        NSLayoutConstraint.activate([
            stack.centerXAnchor.constraint(equalTo: contentContainer.centerXAnchor),
            stack.centerYAnchor.constraint(equalTo: contentContainer.centerYAnchor)
        ])
    }

    @objc private func openAccessibilitySettings() {
        viewModel.openAccessibilitySettings()
    }

    private func showWindowList(apps: [DiscoveredApp]) {
        let scrollView = NSScrollView()
        scrollView.hasVerticalScroller = true
        scrollView.drawsBackground = false
        scrollView.translatesAutoresizingMaskIntoConstraints = false

        let stack = NSStackView()
        stack.orientation = .vertical
        stack.spacing = 4
        stack.edgeInsets = NSEdgeInsets(top: 8, left: 8, bottom: 8, right: 8)
        stack.translatesAutoresizingMaskIntoConstraints = false

        for app in apps {
            let section = DiscoveredAppSectionView(
                app: app,
                onWindowSelected: { [weak self] window in
                    self?.viewModel.activateWindow(window)
                }
            )
            stack.addArrangedSubview(section)
            section.widthAnchor.constraint(equalTo: stack.widthAnchor, constant: -16).isActive = true
        }

        scrollView.documentView = stack
        contentContainer.addSubview(scrollView)
        NSLayoutConstraint.activate([
            scrollView.topAnchor.constraint(equalTo: contentContainer.topAnchor),
            scrollView.leadingAnchor.constraint(equalTo: contentContainer.leadingAnchor),
            scrollView.trailingAnchor.constraint(equalTo: contentContainer.trailingAnchor),
            scrollView.bottomAnchor.constraint(equalTo: contentContainer.bottomAnchor),
            stack.widthAnchor.constraint(equalTo: scrollView.widthAnchor)
        ])
    }
}

// MARK: - Discovered App Section

public final class DiscoveredAppSectionView: NSView {
    private let app: DiscoveredApp
    private let onWindowSelected: (DiscoveredWindow) -> Void
    private var isExpanded = true
    private let windowsStack = NSStackView()
    private weak var headerContainer: ClickableView?

    public init(app: DiscoveredApp, onWindowSelected: @escaping (DiscoveredWindow) -> Void) {
        self.app = app
        self.onWindowSelected = onWindowSelected
        super.init(frame: .zero)
        wantsLayer = true
        layer?.cornerRadius = 6
        layer?.borderWidth = app.hasMatch ? 0.5 : 0
        observeTheme { view, palette in
            if view.app.hasMatch {
                view.layer?.backgroundColor = palette.nsColor(.accent).withAlphaComponent(0.06).cgColor
                view.layer?.borderColor = palette.nsColor(.accent).withAlphaComponent(0.2).cgColor
            } else {
                // A hand-rolled "subtle raised surface" fill, one step up from
                // the list background.
                view.layer?.backgroundColor = palette.nsColor(.surface).cgColor
            }
        }
        setupViews()
    }

    @available(*, unavailable)
    public required init?(coder: NSCoder) { fatalError() }

    private func setupViews() {
        let outerStack = NSStackView()
        outerStack.orientation = .vertical
        outerStack.spacing = 0
        outerStack.translatesAutoresizingMaskIntoConstraints = false

        let headerStack = NSStackView()
        headerStack.orientation = .horizontal
        headerStack.spacing = 6
        headerStack.edgeInsets = NSEdgeInsets(top: 5, left: 8, bottom: 5, right: 8)
        headerStack.translatesAutoresizingMaskIntoConstraints = false

        if let appIcon = app.icon {
            let iconView = NSImageView(image: appIcon)
            iconView.translatesAutoresizingMaskIntoConstraints = false
            NSLayoutConstraint.activate([
                iconView.widthAnchor.constraint(equalToConstant: 16),
                iconView.heightAnchor.constraint(equalToConstant: 16)
            ])
            headerStack.addArrangedSubview(iconView)
        }

        let nameLabel = ThemedLabel(string: app.name, role: .primaryText, textRole: .button)
        headerStack.addArrangedSubview(nameLabel)

        let countLabel = ThemedLabel(string: "(\(app.windows.count))", role: .tertiaryText, textRole: .caption)
        headerStack.addArrangedSubview(countLabel)

        let spacer = NSView()
        spacer.setContentHuggingPriority(.defaultLow, for: .horizontal)
        headerStack.addArrangedSubview(spacer)

        let chevron = NSImageView()
        chevron.image = NSImage(systemSymbolName: "chevron.down", accessibilityDescription: nil)
        chevron.symbolConfiguration = .init(pointSize: 9, weight: .regular)
        chevron.observeTheme { view, palette in
            view.contentTintColor = palette.nsColor(.tertiaryText)
        }
        headerStack.addArrangedSubview(chevron)

        // The header is the section's disclosure control: Tab reaches it, Space
        // or Return toggles it, and VoiceOver reads the app and its count.
        let headerContainer = ClickableView(role: .disclosureTriangle) { [weak self] in
            self?.toggleExpanded()
        }
        headerContainer.translatesAutoresizingMaskIntoConstraints = false
        headerContainer.setAccessibilityLabel(Self.headerLabel(for: app))
        headerContainer.setAccessibilityIdentifier("window-discovery.app.\(app.id)")
        headerContainer.setAccessibilityValue(NSNumber(value: isExpanded))
        self.headerContainer = headerContainer
        headerContainer.addSubview(headerStack)
        NSLayoutConstraint.activate([
            headerStack.topAnchor.constraint(equalTo: headerContainer.topAnchor),
            headerStack.leadingAnchor.constraint(equalTo: headerContainer.leadingAnchor),
            headerStack.trailingAnchor.constraint(equalTo: headerContainer.trailingAnchor),
            headerStack.bottomAnchor.constraint(equalTo: headerContainer.bottomAnchor)
        ])
        outerStack.addArrangedSubview(headerContainer)

        // Windows
        windowsStack.orientation = .vertical
        windowsStack.spacing = 0
        windowsStack.translatesAutoresizingMaskIntoConstraints = false

        for window in app.windows {
            let row = DiscoveredWindowRowView(window: window) { [weak self] selected in
                self?.onWindowSelected(selected)
            }
            windowsStack.addArrangedSubview(row)
        }
        outerStack.addArrangedSubview(windowsStack)

        addSubview(outerStack)
        NSLayoutConstraint.activate([
            outerStack.topAnchor.constraint(equalTo: topAnchor),
            outerStack.leadingAnchor.constraint(equalTo: leadingAnchor),
            outerStack.trailingAnchor.constraint(equalTo: trailingAnchor),
            outerStack.bottomAnchor.constraint(equalTo: bottomAnchor)
        ])
    }

    private func toggleExpanded() {
        isExpanded.toggle()
        windowsStack.isHidden = !isExpanded
        headerContainer?.setAccessibilityValue(NSNumber(value: isExpanded))
    }

    /// "Safari, 3 windows": what VoiceOver reads for a section's header. Pure + testable.
    nonisolated static func headerLabel(for app: DiscoveredApp) -> String {
        let count = app.windows.count
        return "\(app.name), \(count) window\(count == 1 ? "" : "s")"
    }
}

// MARK: - Discovered Window Row

/// One window of a section: a button (Tab reaches it, Space or Return brings
/// the window forward, VoiceOver reads its title).
public final class DiscoveredWindowRowView: ClickableView {
    private let discoveredWindow: DiscoveredWindow
    private var trackingArea: NSTrackingArea?
    private var isHovered = false

    public init(window: DiscoveredWindow, onSelected: @escaping (DiscoveredWindow) -> Void) {
        self.discoveredWindow = window
        super.init(role: .button) { onSelected(window) }
        setAccessibilityLabel(Self.label(for: window))
        setAccessibilityIdentifier("window-discovery.window.\(window.id)")
        setupViews()
    }

    /// The window's title, "Untitled window" for none, and ", match" when it
    /// matches the session. Pure + testable.
    nonisolated static func label(for window: DiscoveredWindow) -> String {
        let title = window.title.isEmpty ? "Untitled window" : window.title
        return window.isMatch ? "\(title), match" : title
    }

    @available(*, unavailable)
    public required init?(coder: NSCoder) { fatalError() }

    private func setupViews() {
        let stack = NSStackView()
        stack.orientation = .horizontal
        stack.spacing = 6
        stack.edgeInsets = NSEdgeInsets(top: 4, left: 24, bottom: 4, right: 8)
        stack.translatesAutoresizingMaskIntoConstraints = false

        let iconTintRole: ThemeRole = discoveredWindow.isMatch ? .accent : .secondaryText
        let icon = NSImageView()
        icon.image = NSImage(systemSymbolName: "macwindow", accessibilityDescription: nil)
        icon.symbolConfiguration = .init(pointSize: 10, weight: .regular)
        icon.observeTheme { view, palette in
            view.contentTintColor = palette.nsColor(iconTintRole)
        }
        icon.translatesAutoresizingMaskIntoConstraints = false
        icon.widthAnchor.constraint(equalToConstant: 16).isActive = true

        let titleLabel = ThemedLabel(
            string: discoveredWindow.title,
            role: discoveredWindow.isMatch ? .primaryText : .secondaryText,
            textRole: .caption
        )
        titleLabel.lineBreakMode = .byTruncatingTail
        titleLabel.maximumNumberOfLines = 1
        titleLabel.setContentCompressionResistancePriority(.defaultLow, for: .horizontal)

        stack.addArrangedSubview(icon)
        stack.addArrangedSubview(titleLabel)

        let spacer = NSView()
        spacer.setContentHuggingPriority(.defaultLow, for: .horizontal)
        stack.addArrangedSubview(spacer)

        if discoveredWindow.isMatch {
            let badge = ThemedLabel(string: "match", role: .accent, textRole: .caption)
            badge.wantsLayer = true
            badge.layer?.cornerRadius = 3
            badge.observeTheme { view, palette in
                view.layer?.backgroundColor = palette.nsColor(.accent).withAlphaComponent(0.1).cgColor
            }
            stack.addArrangedSubview(badge)
        }

        addSubview(stack)
        NSLayoutConstraint.activate([
            stack.topAnchor.constraint(equalTo: topAnchor),
            stack.leadingAnchor.constraint(equalTo: leadingAnchor),
            stack.trailingAnchor.constraint(equalTo: trailingAnchor),
            stack.bottomAnchor.constraint(equalTo: bottomAnchor)
        ])
    }

    public override func updateTrackingAreas() {
        super.updateTrackingAreas()
        if let existing = trackingArea { removeTrackingArea(existing) }
        trackingArea = NSTrackingArea(
            rect: bounds,
            options: [.mouseEnteredAndExited, .activeInKeyWindow],
            owner: self, userInfo: nil
        )
        addTrackingArea(trackingArea!)
    }

    public override func mouseEntered(with event: NSEvent) {
        isHovered = true
        wantsLayer = true
        // A hand-rolled "subtle raised surface" fill for the hover state.
        layer?.backgroundColor = resolvedThemeScope.palette.nsColor(.elevatedSurface).cgColor
    }

    public override func mouseExited(with event: NSEvent) {
        isHovered = false
        layer?.backgroundColor = NSColor.clear.cgColor
    }

}

// MARK: - Clickable View Helper

/// A view that acts as one control: a click, Space or Return, or VoiceOver's
/// press runs `onClick`. It is one accessibility element of `role` (its
/// caller gives it a label and an identifier), takes keyboard focus (Tab's,
/// with Full Keyboard Access on), and draws the focus ring around itself.
public class ClickableView: NSView {
    private let onClick: () -> Void
    private let role: NSAccessibility.Role

    public init(role: NSAccessibility.Role = .button, onClick: @escaping () -> Void) {
        self.onClick = onClick
        self.role = role
        super.init(frame: .zero)
        focusRingType = .exterior
    }

    @available(*, unavailable)
    public required init?(coder: NSCoder) { fatalError() }

    public override func mouseUp(with event: NSEvent) {
        let location = convert(event.locationInWindow, from: nil)
        if bounds.contains(location) {
            onClick()
        }
    }

    // MARK: Keyboard

    public override var acceptsFirstResponder: Bool { true }

    /// Tab stops here only while Full Keyboard Access is on, as it does at a
    /// button: with it off Tab visits text and lists, and this is neither.
    /// A click, an AX focus request and VoiceOver still reach it.
    public override var canBecomeKeyView: Bool {
        FullKeyboardAccess.isEnabled && super.canBecomeKeyView
    }

    public override func keyDown(with event: NSEvent) {
        if Self.isPressKey(event.charactersIgnoringModifiers) {
            onClick()
        } else {
            super.keyDown(with: event)
        }
    }

    /// Space, Return and Enter press the control. Pure + testable.
    nonisolated static func isPressKey(_ characters: String?) -> Bool {
        characters == " " || characters == "\r" || characters == "\u{3}"
    }

    public override var focusRingMaskBounds: NSRect { bounds }

    public override func drawFocusRingMask() {
        NSBezierPath(roundedRect: bounds, xRadius: 4, yRadius: 4).fill()
    }

    // MARK: Accessibility

    public override func isAccessibilityElement() -> Bool { true }

    public override func accessibilityRole() -> NSAccessibility.Role? { role }

    public override func accessibilityPerformPress() -> Bool {
        onClick()
        return true
    }
}
