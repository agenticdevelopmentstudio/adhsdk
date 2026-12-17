import AppKit

extension ApplicationSuiteSettingsLayout {

    /// The own panels of a suite app that runs terminals: the Terminal panel
    /// (`TerminalSettingsPanelViewController`), under Features. One
    /// composition every such app builds its settings from (in the Kitchen
    /// suite, ADTerminal and ADGit), so a test checks the one they use.
    public static func terminalOwnPanels() -> [any ComposableSettingsPanel] {
        [own(TerminalSettingsPanelViewController(), titled: "Terminal")]
    }
}
