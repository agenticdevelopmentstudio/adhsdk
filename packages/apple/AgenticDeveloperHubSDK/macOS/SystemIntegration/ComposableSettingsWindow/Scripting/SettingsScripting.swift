import AppKit
import AgenticDeveloperHubSDKCore

/// One setting for Cocoa Scripting: `setting "terminal_font_size"`. Its id
/// and name are the setting's key, its value is read and set as the boolean,
/// number, text or list the setting stores. A privacy setting resolves by
/// name, so naming it is refused by name, but is never one of `every setting`.
@MainActor
@objc(ScriptableSetting)
public final class ScriptableSetting: NSObject {

    static let className = "setting"

    let settingName: String

    init(name: String) {
        self.settingName = name
        super.init()
    }

    private var entry: SettingsScriptingCatalog.Entry? { SettingsScriptingCatalog.shared.entry(named: settingName) }

    private var isRefused: Bool {
        entry?.isRefused ?? SettingsScriptingPolicy.isPrivate(name: settingName)
    }

    /// Reports the refusal to the running command; true when refused.
    private func refuse(_ operation: String) -> Bool {
        guard isRefused else { return false }
        ScriptingError.unsupported(
            class: Self.className, operation: "\(operation) of the private setting “\(settingName)”")
            .report(to: NSScriptCommand.current())
        return true
    }

    @objc var uniqueID: String { settingName }
    @objc var name: String { settingName }
    @objc var title: String {
        if refuse("reading the title") { return "" }
        return entry?.title ?? settingName
    }

    @objc var settingValue: Any? {
        get {
            if refuse("reading the value") { return nil }
            return entry.map { SettingScriptValue.descriptor($0.read()) }
        }
        set {
            if refuse("setting the value") { return }
            do { try assign(newValue as Any) } catch let error as ScriptingError {
                error.report(to: NSScriptCommand.current())
            } catch {
                // Any other error still reaches the script, so a refused write
                // never reads as a success.
                ScriptingError.failed(class: Self.className, operation: "set", reason: error.localizedDescription)
                    .report(to: NSScriptCommand.current())
            }
        }
    }

    @objc var defaultValue: Any? {
        if refuse("reading the default value") { return nil }
        return entry.map { SettingScriptValue.descriptor($0.defaultValue) }
    }

    /// A list of `any`: each item a descriptor, for the reason the value is.
    @objc var choices: [NSAppleEventDescriptor] {
        if refuse("reading the choices") { return [] }
        return (entry?.choices ?? []).map(SettingScriptValue.descriptor)
    }

    func assign(_ value: Any) throws {
        guard !isRefused else {
            throw ScriptingError.unsupported(
                class: Self.className, operation: "setting the value of the private setting “\(settingName)”")
        }
        guard let entry else { throw ScriptingError.noSuchElement(class: Self.className, id: settingName) }
        try entry.write(value)
    }

    /// `properties of setting …` reads what a script may read, never failing
    /// on a refused one.
    public override nonisolated var scriptingProperties: [String: Any]? {
        get {
            let result = ScriptingValueBox<[String: Any]?>(nil)
            MainActor.assumeIsolated {
                guard !isRefused, let entry else {
                    result.value = ["uniqueID": settingName, "name": settingName]
                    return
                }
                result.value = ["uniqueID": settingName, "name": settingName, "title": entry.title ?? settingName,
                                "settingValue": SettingScriptValue.descriptor(entry.read()),
                                "defaultValue": SettingScriptValue.descriptor(entry.defaultValue),
                                "choices": entry.choices.map(SettingScriptValue.descriptor)]
            }
            return result.value
        }
        set { super.scriptingProperties = newValue }
    }

    public override nonisolated var objectSpecifier: NSScriptObjectSpecifier? {
        applicationElementSpecifier(key: ComposableSettings.AppCoordinator.ScriptingKey.settings) { self.uniqueID }
    }
}

/// One color theme: `theme "Solarized Dark"`. Built-in and imported themes
/// are locked as the Theme panel locks them: they cannot be renamed, and a
/// built-in one cannot be deleted; `duplicate` makes an editable copy.
@MainActor
@objc(ScriptableTheme)
public final class ScriptableTheme: NSObject {

    static let className = "theme"

    let themeID: String
    private let store: ThemeStore

    init(themeID: String, store: ThemeStore) {
        self.themeID = themeID
        self.store = store
        super.init()
    }

    var theme: ColorTheme? { store.theme(withID: themeID) }

    @objc var uniqueID: String { themeID }
    @objc var name: String { theme?.name ?? "" }
    @objc var isBuiltIn: Bool { theme?.isBuiltIn ?? store.isBuiltIn(id: themeID) }
    @objc var isImported: Bool { theme?.isImported ?? false }

    func rename(_ value: Any) throws {
        guard var theme, let name = (ScriptDescriptorValue.decode(value) as? String)?
            .trimmingCharacters(in: .whitespacesAndNewlines) else {
            throw ScriptingError.wrongType(class: Self.className, key: "name")
        }
        guard !theme.isBuiltIn, !theme.isImported, !store.isBuiltIn(id: themeID) else {
            throw ScriptingError.unsupported(
                class: Self.className, operation: "renaming the locked theme “\(theme.name)” (duplicate it to edit)")
        }
        guard !name.isEmpty else {
            throw ScriptingError.failed(class: Self.className, operation: "rename", reason: "A theme needs a name.")
        }
        theme.name = name
        store.update(theme)
    }

    public override nonisolated var objectSpecifier: NSScriptObjectSpecifier? {
        applicationElementSpecifier(key: ComposableSettings.AppCoordinator.ScriptingKey.themes) { self.uniqueID }
    }
}

extension ComposableSettings.AppCoordinator {

    /// The application keys the settings window answers to.
    public enum ScriptingKey {
        public static let settingsVisible = "scriptingSettingsVisible"
        public static let settings = "scriptingSettings"
        public static let themes = "scriptingThemes"
        public static let currentTheme = "scriptingCurrentTheme"
    }

    /// The `setting` and `theme` elements, for `registerScripting(with:)`.
    func registerSettingsScripting(with router: ScriptingRouter) {
        let catalog = SettingsScriptingCatalog.shared
        catalog.loader = { [weak self] in self?.loadPanelsForScripting() }
        let settingFor: (String) -> AnyObject? = { name in
            guard catalog.entry(named: name) != nil || SettingsScriptingPolicy.isPrivate(name: name) else { return nil }
            return ScriptableSetting(name: name)
        }
        router.register(ScriptableElementCollection(
            key: ScriptingKey.settings,
            className: ScriptableSetting.className,
            elements: { catalog.scriptableEntries().map { ScriptableSetting(name: $0.name) } },
            lookup: settingFor,
            nameLookup: settingFor,
            properties: [
                .readOnly("uniqueID"), .readOnly("name"), .readOnly("title"),
                .readOnly("defaultValue"), .readOnly("choices"),
                ScriptableProperty(key: "settingValue", isWritable: true, apply: { element, value in
                    guard let setting = element as? ScriptableSetting else { return }
                    try setting.assign(value)
                })
            ]))

        router.register(ScriptableElementCollection(
            key: ScriptingKey.themes,
            className: ScriptableTheme.className,
            elements: {
                guard let store = ThemeManager.shared?.store else { return [] }
                return store.allThemes.map { ScriptableTheme(themeID: $0.id, store: store) }
            },
            lookup: { id in
                guard let store = ThemeManager.shared?.store, store.theme(withID: id) != nil else { return nil }
                return ScriptableTheme(themeID: id, store: store)
            },
            make: { properties in
                guard let manager = ThemeManager.shared else {
                    throw ScriptingError.unsupported(class: ScriptableTheme.className, operation: "make")
                }
                let name = (properties["name"] as? String)?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
                // Seeded from the theme in use, as the Theme panel's + button is.
                let made = manager.store.addNewTheme(basedOn: manager.currentTheme,
                                                     name: name.isEmpty ? "New Theme" : name)
                return ScriptableTheme(themeID: made.id, store: manager.store)
            },
            delete: { element in
                // With no theme store there is nothing to delete from; saying so
                // keeps the script from reading the delete as done.
                guard let theme = element as? ScriptableTheme, let store = ThemeManager.shared?.store else {
                    throw ScriptingError.unsupported(class: ScriptableTheme.className, operation: "delete")
                }
                guard !store.isBuiltIn(id: theme.themeID) else {
                    throw ScriptingError.unsupported(
                        class: ScriptableTheme.className, operation: "deleting the built-in theme “\(theme.name)”")
                }
                store.delete(id: theme.themeID)
            },
            duplicate: { element in
                guard let source = (element as? ScriptableTheme)?.theme, let store = ThemeManager.shared?.store else {
                    throw ScriptingError.unsupported(class: ScriptableTheme.className, operation: "duplicate")
                }
                let copy = store.duplicate(source)
                return ScriptableTheme(themeID: copy.id, store: store)
            },
            properties: [
                .readOnly("uniqueID"), .readOnly("isBuiltIn"), .readOnly("isImported"),
                .readWrite("name", as: String.self, apply: { element, value in
                    try (element as? ScriptableTheme)?.rename(value)
                })
            ]))
    }

    /// The theme in use, for `current theme`.
    var scriptingCurrentTheme: ScriptableTheme? {
        guard let manager = ThemeManager.shared else { return nil }
        return ScriptableTheme(themeID: manager.currentTheme.id, store: manager.store)
    }

    /// `set current theme to theme "…"`. AppleScript coerces the value to
    /// the property's `theme` type first, so a script passes a theme; a name
    /// or id is still taken, for a caller that bypasses that coercion.
    func setScriptingCurrentTheme(_ value: Any?) {
        guard let manager = ThemeManager.shared else {
            ScriptingError.unsupported(class: "application", operation: "setting the current theme")
                .report(to: NSScriptCommand.current())
            return
        }
        var resolved: Any? = ScriptDescriptorValue.decode(value)
        if let specifier = resolved as? NSScriptObjectSpecifier {
            resolved = specifier.objectsByEvaluatingSpecifier
        }
        let id: String?
        switch resolved {
        case let theme as ScriptableTheme: id = theme.themeID
        case let text as String:
            id = manager.store.theme(withID: text)?.id ?? manager.store.allThemes.first { $0.name == text }?.id
        default: id = nil
        }
        guard let id, manager.store.theme(withID: id) != nil else {
            ScriptingError.failed(class: "application", operation: "set the current theme",
                                  reason: "No theme by that name.")
                .report(to: NSScriptCommand.current())
            return
        }
        manager.selectTheme(id: id)
    }
}
