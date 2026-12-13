import Testing
import AppKit
import Foundation
import AgenticDeveloperHubSDKCore
@testable import AgenticDeveloperHubSDKMacOS

/// A `CaseIterable` setting value, for the enum paths of `SettingScriptValue`.
private enum ScriptTestMode: String, Codable, CaseIterable {
    case light, dark
}

// MARK: - The privacy policy

@Suite("Settings scripting policy")
struct SettingsScriptingPolicyTests {

    @Test("secure settings and the named privacy keys are refused")
    func refusesSecureAndNamed() {
        #expect(SettingsScriptingPolicy.isPrivate(name: "terminal.font_size", isSecure: true))
        #expect(SettingsScriptingPolicy.isPrivate(name: "browser.private_browsing"))
        #expect(SettingsScriptingPolicy.isPrivate(name: "partner.permission_mode"))
        #expect(SettingsScriptingPolicy.isPrivate(name: "ai_api_key"))
    }

    @Test("every key in a privacy family is refused")
    func refusesPrefixes() {
        #expect(SettingsScriptingPolicy.isPrivate(name: "browser.agent_privacy.enabled"))
        #expect(SettingsScriptingPolicy.isPrivate(name: "browser.privacy.anything"))
        #expect(SettingsScriptingPolicy.isPrivate(name: "secrets.locked"))
        #expect(SettingsScriptingPolicy.isPrivate(name: "partner.allowed_tools"))
    }

    @Test("ordinary settings are scriptable")
    func allowsOrdinary() {
        #expect(!SettingsScriptingPolicy.isPrivate(name: "terminal.font_size"))
        #expect(!SettingsScriptingPolicy.isPrivate(name: "theme.selected_theme_id"))
        #expect(!SettingsScriptingPolicy.isPrivate(name: "browser.home_page"))
    }
}

// MARK: - Values

@Suite("Setting script values")
struct SettingScriptValueTests {

    @Test("plain values are booleans, numbers, text and flat lists of them")
    func plainValues() {
        #expect(SettingScriptValue.isPlain(NSNumber(value: true)))
        #expect(SettingScriptValue.isPlain("text"))
        #expect(SettingScriptValue.isPlain(NSNull()))
        #expect(SettingScriptValue.isPlain([NSNumber(value: 1), "a"] as [Any]))
        #expect(!SettingScriptValue.isPlain([[NSNumber(value: 1)]] as [Any]))
        #expect(!SettingScriptValue.isPlain(["k": "v"] as [String: Any]))
    }

    @Test("an any-typed value answers as a descriptor of its own kind")
    func descriptors() {
        #expect(SettingScriptValue.descriptor(NSNumber(value: true)).descriptorType == typeTrue
            || SettingScriptValue.descriptor(NSNumber(value: true)).descriptorType == typeBoolean)
        #expect(SettingScriptValue.descriptor(NSNumber(value: true)).booleanValue)
        #expect(SettingScriptValue.descriptor(NSNumber(value: 13)).int32Value == 13)
        #expect(SettingScriptValue.descriptor(NSNumber(value: 13)).descriptorType == typeSInt32)
        #expect(SettingScriptValue.descriptor(NSNumber(value: 1.5)).doubleValue == 1.5)
        #expect(SettingScriptValue.descriptor("dark").stringValue == "dark")
        let list = SettingScriptValue.descriptor(["top", "left"] as [Any])
        #expect(list.numberOfItems == 2)
        #expect(list.atIndex(2)?.stringValue == "left")
    }

    @Test("an enum reads as its raw value, with its raw values as choices")
    func enumValues() {
        #expect(SettingScriptValue.script(ScriptTestMode.dark) as? String == "dark")
        #expect(SettingScriptValue.choices(of: ScriptTestMode.self).compactMap { $0 as? String } == ["light", "dark"])
        #expect(SettingScriptValue.choices(of: Int.self).isEmpty)
    }

    @Test("a value is decoded as given, from text that spells it, and a number as a boolean")
    func decodes() throws {
        #expect(try SettingScriptValue.decode(15, as: Int.self, like: NSNumber(value: 12), name: "n") == 15)
        #expect(try SettingScriptValue.decode("15", as: Int.self, like: NSNumber(value: 12), name: "n") == 15)
        #expect(try SettingScriptValue.decode(1, as: Bool.self, like: NSNumber(value: false), name: "b"))
        #expect(try SettingScriptValue.decode("true", as: Bool.self, like: NSNumber(value: false), name: "b"))
        #expect(try SettingScriptValue.decode("dark", as: ScriptTestMode.self, like: "light", name: "m") == .dark)
        #expect(try SettingScriptValue.decode("15", as: String.self, like: "x", name: "t") == "15")
    }

    @Test("a wrong value fails naming the setting and, for an enum, its values")
    func refusesWrongValues() {
        do {
            _ = try SettingScriptValue.decode("purple", as: ScriptTestMode.self, like: "light", name: "app.mode")
            Issue.record("decoded an unknown enum value")
        } catch let error as ScriptingError {
            let text = "\(error)"
            #expect(text.contains("app.mode"))
            #expect(text.contains("light, dark"))
        } catch {
            Issue.record("unexpected error \(error)")
        }
        #expect(throws: ScriptingError.self) {
            _ = try SettingScriptValue.decode("many", as: Int.self, like: NSNumber(value: 1), name: "n")
        }
    }
}

// MARK: - Collections

@Suite("Element collection name lookup")
@MainActor
struct ElementCollectionNameLookupTests {

    @Test("a name lookup answers names the elements do not list")
    func nameLookupWins() {
        let listed = RegistryTestWidget(id: "1", name: "Listed")
        let hidden = RegistryTestWidget(id: "2", name: "Hidden")
        let collection = ScriptableElementCollection(
            key: "widgets", className: "widget",
            elements: { [listed] },
            nameLookup: { $0 == "Hidden" ? hidden : nil })
        #expect(collection.element(named: "Hidden") === hidden)
        #expect(collection.element(named: "Listed") == nil)
    }

    @Test("without one, elements are found by name")
    func defaultSearch() {
        let listed = RegistryTestWidget(id: "1", name: "Listed")
        let collection = ScriptableElementCollection(key: "widgets", className: "widget", elements: { [listed] })
        #expect(collection.element(named: "Listed") === listed)
        #expect(collection.element(named: 42) == nil)
    }
}

// MARK: - Themes

@Suite("Theme scripting")
@MainActor
struct ThemeScriptingTests {

    @Test("a custom theme is renamed; a built-in one is locked")
    func renameRules() throws {
        let store = ThemeStore(storage: ExtensionTestThemeStorage())
        let builtIn = try #require(store.allThemes.first { store.isBuiltIn(id: $0.id) })
        let made = store.addNewTheme(basedOn: builtIn, name: "Mine")
        let custom = ScriptableTheme(themeID: made.id, store: store)
        #expect(!custom.isBuiltIn)
        try custom.rename("Renamed")
        #expect(store.theme(withID: made.id)?.name == "Renamed")
        #expect(throws: ScriptingError.self) { try custom.rename("   ") }
        #expect(throws: ScriptingError.self) { try custom.rename(3) }

        let locked = ScriptableTheme(themeID: builtIn.id, store: store)
        #expect(locked.isBuiltIn)
        #expect(throws: ScriptingError.self) { try locked.rename("Nope") }
        #expect(store.theme(withID: builtIn.id)?.name == builtIn.name)
    }

    @Test("a duplicate is an editable copy")
    func duplicateIsEditable() throws {
        let store = ThemeStore(storage: ExtensionTestThemeStorage())
        let builtIn = try #require(store.allThemes.first { store.isBuiltIn(id: $0.id) })
        let copy = ScriptableTheme(themeID: store.duplicate(builtIn).id, store: store)
        #expect(!copy.isBuiltIn)
        try copy.rename("Copy Renamed")
        #expect(copy.name == "Copy Renamed")
    }
}

// MARK: - Test home settings

@Suite("Test home settings")
struct TestHomeSettingsTests {

    @Test("no test home, no settings file")
    @MainActor
    func noTestHome() {
        #expect(TestHomeSettings.settingsURL(environment: [:]) == nil)
        #expect(TestHomeSettings.settingsURL(environment: ["APP_TEST_HOME": ""]) == nil)
    }

    @Test("a test home keeps its settings inside the scratch home")
    @MainActor
    func insideTestHome() throws {
        let url = try #require(TestHomeSettings.settingsURL(environment: ["APP_TEST_HOME": "/tmp/scratch-home"]))
        #expect(url.path.hasPrefix("/tmp/scratch-home/"))
        #expect(url.lastPathComponent == TestHomeSettings.fileName)
    }
}

// MARK: - Application properties

@Suite("Tab positions scripting")
@MainActor
struct TabPositionsScriptingTests {

    @Test("edge names, one or a list, in any case")
    func parsesNames() throws {
        #expect(try TabPositionMenuFeature.positions(from: "Left").edges == [.left])
        #expect(try TabPositionMenuFeature.positions(from: ["top", "bottom"]).edges == [.top, .bottom])
    }

    @Test("an empty list or an unknown edge is refused")
    func refuses() {
        #expect(throws: ScriptingError.self) { _ = try TabPositionMenuFeature.positions(from: [String]()) }
        #expect(throws: ScriptingError.self) { _ = try TabPositionMenuFeature.positions(from: "middle") }
        #expect(throws: ScriptingError.self) { _ = try TabPositionMenuFeature.positions(from: nil) }
    }
}

@Suite("Command-line tool scripting")
@MainActor
struct CommandLineToolScriptingTests {

    @Test("the tool links into the test home's bin folder under a test home")
    func userBinFollowsTestHome() {
        let scratch = CommandLineToolLink.userBinDirectory(environment: ["APP_TEST_HOME": "/tmp/scratch-home"])
        #expect(scratch.path == "/tmp/scratch-home/.local/bin")
        let owner = CommandLineToolLink.userBinDirectory(environment: [:])
        #expect(owner.path == FileManager.default.homeDirectoryForCurrentUser
            .appendingPathComponent(".local/bin").path)
    }

    @Test("each link state has a script word")
    func stateWords() throws {
        let root = try ExtensionFixtures.makeTemporaryDirectory("CommandLineToolScriptingTests")
        defer { try? FileManager.default.removeItem(at: root) }
        let tool = root.appendingPathComponent("tool")
        try Data("#!/bin/sh\n".utf8).write(to: tool)
        try FileManager.default.setAttributes([.posixPermissions: 0o755], ofItemAtPath: tool.path)
        let bin = root.appendingPathComponent("bin", isDirectory: true)
        let link = CommandLineToolLink(name: "tool", tool: tool, directory: bin)
        #expect(CommandLineToolFeature.scriptState(link.state) == "not installed")
        try link.install()
        #expect(CommandLineToolFeature.scriptState(link.state) == "installed")
        try link.uninstall()
        #expect(CommandLineToolFeature.scriptState(link.state) == "not installed")
        try Data().write(to: link.linkURL)
        #expect(CommandLineToolFeature.scriptState(link.state) == "occupied")
    }
}

@Suite("App updates scripting")
@MainActor
struct AppUpdatesScriptingTests {

    private final class Recorder {
        var automatic = false
        var quietChecks = 0
        var loudChecks = 0
        var canCheck = true
    }

    private func feature(_ recorder: Recorder, offersAutomaticInstall: Bool = true) -> AppUpdatesFeature {
        AppUpdatesFeature(
            checkForUpdates: { recorder.loudChecks += 1 },
            canCheckForUpdates: { recorder.canCheck },
            installsUpdatesAutomatically: { recorder.automatic },
            setInstallsUpdatesAutomatically: { recorder.automatic = $0 },
            offersAutomaticInstall: offersAutomaticInstall,
            checkQuietly: { recorder.quietChecks += 1 })
    }

    @Test("the properties read and write through the updater")
    func properties() {
        let recorder = Recorder()
        let feature = feature(recorder)
        defer { feature.unregister() }
        let key = AppUpdatesFeature.ScriptingKey.installsAutomatically
        #expect(feature.value(forScriptingKey: key) as? Bool == false)
        feature.setValue(true, forScriptingKey: key)
        #expect(recorder.automatic)
        #expect(feature.value(forScriptingKey: AppUpdatesFeature.ScriptingKey.canCheck) as? Bool == true)
    }

    @Test("a build that never checks unasked refuses automatic installs")
    func refusesWithoutBackgroundChecks() {
        let recorder = Recorder()
        let feature = feature(recorder, offersAutomaticInstall: false)
        defer { feature.unregister() }
        feature.setValue(true, forScriptingKey: AppUpdatesFeature.ScriptingKey.installsAutomatically)
        #expect(!recorder.automatic)
    }

    @Test("check for updates checks quietly, and not while a check runs")
    func checksQuietly() {
        let recorder = Recorder()
        let feature = feature(recorder)
        defer { feature.unregister() }
        #expect(feature.scriptCheckForUpdates())
        #expect(recorder.quietChecks == 1)
        #expect(recorder.loudChecks == 0)
        recorder.canCheck = false
        #expect(!feature.scriptCheckForUpdates())
        #expect(recorder.quietChecks == 1)
    }
}

@Suite("VSC extension scripting")
@MainActor
struct VSCExtensionScriptingTests {

    private static let manifest = """
    {
        "name": "quiet",
        "publisher": "test",
        "version": "1.2.3",
        "engines": { "vscode": "^1.74.0" }
    }
    """

    @Test("installed extensions are elements, found by any-case id, and enabled is writable")
    func extensionElements() throws {
        try withInMemorySettings {
            let root = try ExtensionFixtures.makeTemporaryDirectory("VSCExtensionScriptingTests")
            defer { try? FileManager.default.removeItem(at: root) }
            try ExtensionFixtures.write(Self.manifest, to: "package.json",
                                        in: root.appendingPathComponent("quiet-1.2.3"))
            let coordinator = ExtensionsCoordinator(
                searchPaths: [root], themeStore: ThemeStore(storage: ExtensionTestThemeStorage()), viewRegistry: nil)
            defer { coordinator.unregister() }

            let router = ScriptingRouter()
            coordinator.registerExtensionScripting(with: router)
            let collection = try #require(router.collection(forKey: ExtensionsCoordinator.ScriptingKey.extensions))
            #expect(collection.elements().count == 1)

            let element = try #require(collection.element(uniqueID: "TEST.Quiet") as? ScriptableVSCExtension)
            #expect(element.uniqueID == "test.quiet")
            #expect(element.version == "1.2.3")
            #expect(element.publisher == "test")
            #expect(element.enabled)

            let enabled = try #require(collection.property(forKey: "enabled"))
            try enabled.assign(false, to: element, className: collection.className)
            #expect(!coordinator.registry.isEnabled("test.quiet"))
            #expect(throws: ScriptingError.self) {
                try enabled.assign("maybe", to: element, className: collection.className)
            }
            #expect(collection.element(uniqueID: "nobody.here") == nil)
        }
    }
}

// MARK: - A panel that reads its setting before the catalog builds it

@Suite("Excluded files panel scripting")
@MainActor
struct ExcludedFilesPanelScriptingTests {

    @Test("building the panel's view under capture names its one setting")
    func catalogLearnsExcludedPatterns() throws {
        try withInMemorySettings {
            let catalog = SettingsScriptingCatalog.shared
            let panel = ExcludedFilesSettingsPanelViewController()
            catalog.capture { _ = panel.view }
            let entry = try #require(catalog.entry(named: UserSettings.fileBrowserExcludedPatterns.name))
            #expect(entry.title == "Excluded")
            #expect(!entry.isRefused)
        }
    }
}

// MARK: - Settings that are not plain, and panels that read through the mirror

@Suite("Settings that read as JSON text")
@MainActor
struct JSONTextSettingScriptingTests {

    @Test("a record setting is recorded, reads as its JSON text and is set from JSON text")
    func recordSettingRoundTrips() throws {
        try withInMemorySettings {
            let catalog = SettingsScriptingCatalog.shared
            let key = UserSetting<[String: Int]>("test.script_record", default: [:])
            catalog.capture { #expect(catalog.record(key)) }
            let entry = try #require(catalog.entry(named: "test.script_record"))
            #expect(entry.defaultValue as? String == "{}")
            try entry.write("{\"b\": 2, \"a\": 1}")
            #expect(UserSettings.shared.get(key) == ["a": 1, "b": 2])
            #expect(entry.read() as? String == "{\"a\":1,\"b\":2}")
        }
    }

    @Test("a list holding records reads as one JSON text, not a list of them")
    func listOfRecordsIsOneText() {
        let json: Any = [["k": "v"]] as [Any]
        #expect(SettingScriptValue.scriptObject(json) as? String == "[{\"k\":\"v\"}]")
        #expect(SettingScriptValue.kind(of: ["k": "v"] as [String: Any]) == "JSON text of a record")
    }

    @Test("text that is not JSON of the record fails")
    func refusesBadJSON() throws {
        try withInMemorySettings {
            let catalog = SettingsScriptingCatalog.shared
            let key = UserSetting<[String: Int]>("test.script_record_bad", default: [:])
            catalog.capture { catalog.record(key) }
            let entry = try #require(catalog.entry(named: "test.script_record_bad"))
            #expect(throws: ScriptingError.self) { try entry.write("not json") }
        }
    }

    @Test("building the Projects panel under capture names both directory lists")
    func projectsPanelNamesItsLists() throws {
        try withInMemorySettings {
            let catalog = SettingsScriptingCatalog.shared
            let panel = ProjectsSettingsPanelViewController()
            catalog.capture { _ = panel.view }
            let directories = try #require(catalog.entry(named: UserSettings.projectDirectories.name))
            #expect(directories.title == "Project Directories")
            #expect(!directories.isRefused)
            #expect(catalog.entry(named: UserSettings.projectSkippedDirectories.name) != nil)
        }
    }

    @Test("building the Key Commands panel under capture names its bindings")
    func keyCommandsPanelNamesItsBindings() throws {
        try withInMemorySettings {
            let catalog = SettingsScriptingCatalog.shared
            let panel = KeyCommandsSettingsPanelViewController()
            catalog.capture { _ = panel.view }
            let entry = try #require(catalog.entry(named: UserSettings.keyCommandBindings.name))
            #expect(entry.title == "Key Commands")
            #expect(entry.read() is String)
        }
    }

    @Test("a provider picker under capture names a shared model setting with no provider configured")
    func providerPickerNamesSharedModel() throws {
        try withInMemorySettings {
            let catalog = SettingsScriptingCatalog.shared
            let selected = UserSetting<String>("test.scripting.picker.\(UUID().uuidString)", default: "")
            catalog.capture {
                _ = ProviderModelPickerView(
                    source: DaemonProviderRegistrySource(service: StubDaemonService(configs: [])),
                    selectedSetting: selected,
                    leadingChoices: [.init(label: "Default (Claude CLI)", value: "")],
                    modelSetting: { _ in UserSettings.stenographerAIOversightModel })
            }
            let entry = try #require(catalog.entry(named: UserSettings.stenographerAIOversightModel.name))
            #expect(entry.title == "AI Model")
            #expect(!entry.isRefused)
        }
    }

    @Test("a provider picker whose model is per provider names no model for a sentinel")
    func providerPickerLeavesPerProviderModel() {
        withInMemorySettings {
            let catalog = SettingsScriptingCatalog.shared
            let selected = UserSetting<String>("test.scripting.picker.\(UUID().uuidString)", default: "")
            let perProvider = UserSetting<String>("test.scripting.picker.model.\(UUID().uuidString)", default: "")
            catalog.capture {
                _ = ProviderModelPickerView(
                    source: DaemonProviderRegistrySource(service: StubDaemonService(configs: [])),
                    selectedSetting: selected,
                    modelSetting: { id in id == nil ? nil : perProvider })
            }
            #expect(catalog.entry(named: perProvider.name) == nil)
        }
    }
}
