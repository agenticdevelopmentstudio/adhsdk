import AppKit

/// The `Dock and Menu Bar` group a host with the global menu adds to its
/// General settings: `Show in Dock`, `Show in menu bar` and the `Menu bar
/// icon` chooser, each following the host's presentation, so a switch the
/// at-least-one rule moves is shown moved, and the chooser dims while the
/// menu bar switch is off.
@MainActor
public final class ApplicationSuiteDockAndMenuBarGroup {

    public static let title = "Dock and Menu Bar"
    public static let showInDockTitle = "Show in Dock"
    public static let showInMenuBarTitle = "Show in menu bar"
    public static let menuBarIconTitle = "Menu bar icon"
    public static let showInDockIdentifier = "settings.general.show-in-dock"
    public static let showInMenuBarIdentifier = "settings.general.show-in-menu-bar"

    /// The group view, for the General panel.
    public let view: ComposableSettings.GroupView

    /// The two switch rows and the chooser.
    public let dockRow: ComposableSettings.CheckboxView
    public let menuBarRow: ComposableSettings.CheckboxView
    public let chooser: ApplicationSuiteMenuBarIconChooser
    public let chooserLabel: NSTextField

    private let dockModel: ComposableSettings.ViewModel<Bool>
    private let menuBarModel: ComposableSettings.ViewModel<Bool>
    private let presentation: ApplicationSuiteHostPresentation

    public init(presentation: ApplicationSuiteHostPresentation) {
        self.presentation = presentation
        dockModel = ComposableSettings.ViewModel<Bool>(
            title: Self.showInDockTitle,
            get: { [weak presentation] in presentation?.state.showsInDock ?? true },
            set: { [weak presentation] in presentation?.setShowsInDock($0) })
        menuBarModel = ComposableSettings.ViewModel<Bool>(
            title: Self.showInMenuBarTitle,
            get: { [weak presentation] in presentation?.state.showsInMenuBar ?? true },
            set: { [weak presentation] in presentation?.setShowsInMenuBar($0) })
        dockRow = ComposableSettings.CheckboxView(with: dockModel)
        dockRow.toggle.setAccessibilityIdentifier(Self.showInDockIdentifier)
        menuBarRow = ComposableSettings.CheckboxView(with: menuBarModel)
        menuBarRow.toggle.setAccessibilityIdentifier(Self.showInMenuBarIdentifier)

        chooser = ApplicationSuiteMenuBarIconChooser(
            icons: presentation.globalMenu.icons, chosenID: presentation.chosenIcon.id)
        chooser.onChoose = { [weak presentation] id in presentation?.chooseIcon(id: id) }
        chooserLabel = ComposableSettings.makeRowLabel(Self.menuBarIconTitle)
        let chooserRow = NSView.makeSettingsRow([chooserLabel, chooser])

        view = ComposableSettings.GroupView(withTitle: Self.title)
        view.addSettingSubview(dockRow)
        view.addSettingSubview(menuBarRow)
        view.addSettingSubview(chooserRow)

        presentation.addObserver { [weak self] in self?.refresh() }
        refresh()
    }

    /// Shows the presentation's current state.
    public func refresh() {
        dockModel.revert()
        menuBarModel.revert()
        chooser.setChosenID(presentation.chosenIcon.id)
        chooser.isEnabled = presentation.state.showsInMenuBar
        chooserLabel.alphaValue = presentation.state.showsInMenuBar ? 1 : 0.5
    }
}
