import AgenticDeveloperHubSDKCore

extension UserSettings {

    /// What the user authored for each key command, keyed by
    /// ``KeyCommandDescriptor/id``.
    ///
    /// This is the **authored** state and the single source of truth. A global
    /// command is *applied* by handing its effective chord to
    /// `KeyboardShortcuts`, which keeps its own `UserDefaults` entry — that
    /// entry is derived state, and reading it back as "what the user asked for"
    /// loses the difference between a command switched off and one never bound.
    ///
    /// The key is a stable storage name: do not rename it.
    public static let keyCommandBindings = UserSetting<[String: KeyCommandBinding]>(
        "keyCommandBindings", default: [:])

    /// What the user authored for the commands of shared sections
    /// (``KeyCommandSection/isShared``), keyed as ``keyCommandBindings`` is.
    /// In an application suite this key is shared, so a binding set in one
    /// app is the binding in every app; every other command's binding stays
    /// the app's own.
    public static let sharedKeyCommandBindings = UserSetting<[String: KeyCommandBinding]>(
        SharedSettingKeys.sharedKeyCommandBindings, default: [:])
}
