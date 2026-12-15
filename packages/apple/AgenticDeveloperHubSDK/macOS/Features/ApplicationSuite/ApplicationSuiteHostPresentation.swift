import AgenticDeveloperHubSDKCore
import AppKit
import OSLog

/// Applies a host's global menu: its Dock switch (the activation policy),
/// its menu bar switch (the status item) and its chosen menu bar icon (the
/// status item's image), at launch from what is stored and at once on each
/// change, with no relaunch. Every change is stored.
@MainActor
public final class ApplicationSuiteHostPresentation {

    /// The host's declaration.
    public let globalMenu: ApplicationSuiteGlobalMenu

    /// The switches, keeping the at-least-one rule.
    public private(set) var state: ApplicationSuiteDockAndMenuBarState

    /// The chosen icon: the stored one when the host still declares it,
    /// else the first declared.
    public private(set) var chosenIcon: ApplicationSuiteMenuBarIcon

    private let store: any ApplicationSuiteHostPresentationStore
    private let statusItemHost: any ApplicationSuiteStatusItemHost
    private let applyActivationPolicy: (NSApplication.ActivationPolicy) -> Void
    private let makeMenu: () -> NSMenu
    private var menu: NSMenu?
    private var observers: [() -> Void] = []

    /// - Parameters:
    ///   - globalMenu: the declaration.
    ///   - store: where the switches and the icon are kept.
    ///   - statusItemHost: shows and removes the status item.
    ///   - applyActivationPolicy: sets the app's activation policy.
    ///   - makeMenu: builds the status item's menu, once, when first shown.
    public init(
        globalMenu: ApplicationSuiteGlobalMenu,
        store: any ApplicationSuiteHostPresentationStore = UserSettingsHostPresentationStore(),
        statusItemHost: any ApplicationSuiteStatusItemHost = SystemApplicationSuiteStatusItemHost(),
        applyActivationPolicy: @escaping (NSApplication.ActivationPolicy) -> Void = {
            NSApplication.shared.setActivationPolicy($0)
        },
        makeMenu: @escaping () -> NSMenu
    ) {
        self.globalMenu = globalMenu
        self.store = store
        self.statusItemHost = statusItemHost
        self.applyActivationPolicy = applyActivationPolicy
        self.makeMenu = makeMenu
        self.state = Self.storedState(in: store)
        self.chosenIcon = globalMenu.icon(withID: store.menuBarIconID)
    }

    /// The stored switches with the rule applied: both on when nothing is
    /// stored, the menu bar on when both are stored off.
    static func storedState(
        in store: any ApplicationSuiteHostPresentationStore
    ) -> ApplicationSuiteDockAndMenuBarState {
        ApplicationSuiteDockAndMenuBarState(
            showsInDock: store.showsInDock ?? true, showsInMenuBar: store.showsInMenuBar ?? true)
    }

    /// Applies the stored state: the activation policy, and the status item
    /// when the menu bar switch is on.
    public func start() {
        apply()
    }

    /// The status item shown now, or nil.
    public var statusItem: NSStatusItem? { statusItemHost.statusItem }

    /// Sets the Dock switch, keeping the rule, and applies it at once.
    public func setShowsInDock(_ isOn: Bool) {
        update(state.settingDock(isOn))
    }

    /// Sets the menu bar switch, keeping the rule, and applies it at once.
    public func setShowsInMenuBar(_ isOn: Bool) {
        update(state.settingMenuBar(isOn))
    }

    /// Chooses the declared icon with this id (the first declared when none
    /// has it), stores it and shows it in the status item at once.
    public func chooseIcon(id: String) {
        chosenIcon = globalMenu.icon(withID: id)
        store.menuBarIconID = chosenIcon.id
        apply()
        notify()
    }

    /// Calls `observer` after every change (a settings row following it).
    public func addObserver(_ observer: @escaping () -> Void) {
        observers.append(observer)
    }

    private func update(_ newState: ApplicationSuiteDockAndMenuBarState) {
        state = newState
        store.showsInDock = newState.showsInDock
        store.showsInMenuBar = newState.showsInMenuBar
        apply()
        notify()
    }

    private func apply() {
        applyActivationPolicy(state.showsInDock ? .regular : .accessory)
        if state.showsInMenuBar {
            let menu = self.menu ?? makeMenu()
            self.menu = menu
            statusItemHost.show(image: chosenIcon.statusItemImage, menu: menu)
        } else {
            statusItemHost.remove()
        }
        let dock = state.showsInDock ? "on" : "off", bar = state.showsInMenuBar ? "on" : "off"
        let icon = chosenIcon.id
        Self.logger.info(
            "dock \(dock, privacy: .public) menu bar \(bar, privacy: .public) icon \(icon, privacy: .public)")
    }

    private func notify() {
        observers.forEach { $0() }
    }
}

extension ApplicationSuiteHostPresentation: Loggable {
    public static nonisolated let logger = makeLogger()
}
