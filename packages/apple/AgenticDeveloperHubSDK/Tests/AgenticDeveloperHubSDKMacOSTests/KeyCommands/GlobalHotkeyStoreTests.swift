import XCTest
@preconcurrency import KeyboardShortcuts
@testable import AgenticDeveloperHubSDKMacOS

/// A global command's chord is the user's: withdrawing its section (at quit,
/// or when a feature stops) releases the hotkey and never erases what was
/// saved, and a copy under a test home never reaches `KeyboardShortcuts`, so
/// it cannot touch the owner's `UserDefaults.standard`.
@MainActor
final class GlobalHotkeyStoreTests: XCTestCase {
    private let chord = KeyboardShortcuts.Shortcut(.f19, modifiers: [.command, .option])
    private var usedIDs: [String] = []
    private var registries: [KeyCommandRegistry] = []

    override func tearDown() async throws {
        for registry in registries { usedIDs.forEach(registry.resetBinding(for:)) }
        try await super.tearDown()
    }

    func testUninstallingASectionReleasesItsGlobalChordAndKeepsItSaved() {
        let store = InertHotkeyStore()
        let registry = makeRegistry(store)
        let id = id("palette")
        registry.install(globalSection(id))
        registry.setBinding(KeyCommandBinding(shortcut: chord, isEnabled: true), for: id)
        let name = "keyCommand.\(id)"
        XCTAssertEqual(store.shortcuts[name], chord)

        registry.uninstall(sectionTitled: "Global")

        XCTAssertEqual(store.shortcuts[name], chord, "withdrawing a section erased the saved chord")
        XCTAssertEqual(store.released, [name])
        XCTAssertEqual(registry.binding(for: id).shortcut, chord, "the authored binding went with it")
    }

    func testReinstallingBringsTheSavedChordBack() {
        let store = InertHotkeyStore()
        let registry = makeRegistry(store)
        let id = id("again")
        registry.install(globalSection(id))
        registry.setBinding(KeyCommandBinding(shortcut: chord, isEnabled: true), for: id)
        registry.uninstall(sectionTitled: "Global")
        registry.install(globalSection(id))
        XCTAssertEqual(store.shortcuts["keyCommand.\(id)"], chord)
    }

    func testAGlobalHandlerRunsTheInstalledCommand() {
        let store = InertHotkeyStore()
        let registry = makeRegistry(store)
        let id = id("run")
        var ran = 0
        registry.install(KeyCommandSection(title: "Global", scope: .global, commands: [
            KeyCommandDescriptor(id: id, title: "Run", run: { ran += 1 })
        ]))
        store.press(KeyboardShortcuts.Name("keyCommand.\(id)"))
        XCTAssertEqual(ran, 1)
        registry.uninstall(sectionTitled: "Global")
        store.press(KeyboardShortcuts.Name("keyCommand.\(id)"))
        XCTAssertEqual(ran, 1, "a withdrawn command still ran")
    }

    func testATestHomeGetsTheInertStore() {
        XCTAssertTrue(GlobalHotkeyStores.standard(environment: ["APP_TEST_HOME": "/tmp/scratch"]) is InertHotkeyStore)
        XCTAssertTrue(GlobalHotkeyStores.standard(environment: [:]) is KeyboardShortcutsHotkeyStore)
        XCTAssertTrue(GlobalHotkeyStores.standard(environment: ["APP_TEST_HOME": ""]) is KeyboardShortcutsHotkeyStore)
    }

    /// The production store: `release` unregisters and leaves the saved chord
    /// in `UserDefaults` (here the test process's own domain).
    func testKeyboardShortcutsReleaseKeepsTheSavedChord() {
        let store = KeyboardShortcutsHotkeyStore()
        let name = KeyboardShortcuts.Name("globalHotkeyStoreTests.release")
        defer { KeyboardShortcuts.setShortcut(nil, for: name) }
        store.setShortcut(chord, for: name)
        XCTAssertEqual(store.shortcut(for: name), chord)

        store.release(name)

        XCTAssertEqual(KeyboardShortcuts.getShortcut(for: name), chord)
        XCTAssertFalse(KeyboardShortcuts.isEnabled(for: name))
        store.setShortcut(chord, for: name)
        XCTAssertTrue(KeyboardShortcuts.isEnabled(for: name), "setting the saved chord again did not register it")
    }

    private func makeRegistry(_ store: GlobalHotkeyStore) -> KeyCommandRegistry {
        let registry = KeyCommandRegistry(hotkeys: store)
        registries.append(registry)
        return registry
    }

    private func id(_ name: String) -> String {
        let id = "globalHotkeyStoreTests.\(name)"
        usedIDs.append(id)
        return id
    }

    private func globalSection(_ id: String) -> KeyCommandSection {
        KeyCommandSection(title: "Global", scope: .global, commands: [
            KeyCommandDescriptor(id: id, title: "Command", run: {})
        ])
    }
}
