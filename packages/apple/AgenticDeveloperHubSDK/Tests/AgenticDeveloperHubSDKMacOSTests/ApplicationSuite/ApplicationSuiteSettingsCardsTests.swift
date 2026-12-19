import AIPluginKit
import AgenticDeveloperHubSDKCore
import AgenticDeveloperHubSDKPermissions
import AppKit
import XCTest
@testable import AgenticDeveloperHubSDKMacOS

/// Criterion 3.2: each listed panel splits its settings into a card titled
/// "Shared" and a card titled with the app's name, and shows only the cards
/// that hold something. The panels are the ones the host and helper types
/// build, their views loaded and read with `ScopeCard.cards(in:)` (the card
/// headings and the buttons and labels under each), under a scratch home.
@MainActor
final class ApplicationSuiteSettingsCardsTests: XCTestCase {

    private var scratch: ApplicationSuiteScratch!
    private let suite = ApplicationSuiteFixture.definition(daemon: "ADHDaemon")
    private typealias Card = ComposableSettings.ScopeCard

    override func setUp() async throws {
        try await super.setUp()
        scratch = try ApplicationSuiteScratch()
    }

    override func tearDown() async throws {
        scratch.remove()
        try await super.tearDown()
    }

    private func helper(
        _ name: String = "ADEmail", ownCommands: Bool = true, accounts: [any Account] = [],
        vault: PrivacyWordsVault? = nil
    ) -> ApplicationSuiteHelperAppDelegate {
        let app = ApplicationSuiteHelperAppDelegate(
            definition: suite, helperName: name, environment: scratch.testHomeEnvironment)
        prepare(app, ownCommands: ownCommands, accounts: accounts, vault: vault)
        return app
    }

    private func host() -> ApplicationSuiteHostAppDelegate {
        let app = ApplicationSuiteHostAppDelegate(
            definition: suite, globalMenu: nil, environment: scratch.testHomeEnvironment)
        prepare(app, ownCommands: false, accounts: [], vault: nil)
        return app
    }

    private func prepare(
        _ app: ApplicationSuiteAppDelegate, ownCommands: Bool, accounts: [any Account], vault: PrivacyWordsVault?
    ) {
        app.holdsActivationProhibited = true
        let registry = KeyCommandRegistry(hotkeys: InertHotkeyStore())
        registry.install(ApplicationSuiteKeyCommands.section {})
        if ownCommands {
            registry.install(KeyCommandSection(title: "Mail", scope: .app, commands: [
                KeyCommandDescriptor(id: "ademail.compose", title: "Compose", run: {})
            ]))
        }
        app.keyCommandRegistry = registry
        app.accounts = AccountRegistry(accounts: accounts)
        app.privacyVault = vault
        app.makeSettingsWindow()
    }

    private func cards(
        _ listed: ApplicationSuiteSettingsLayout.ListedPanel, in app: ApplicationSuiteAppDelegate
    ) throws -> [Card.Contents] {
        let panel = try XCTUnwrap(app.listedSettingsPanels[listed], "\(listed)")
        let view = panel.view
        view.frame = NSRect(x: 0, y: 0, width: 700, height: 600)
        view.layoutSubtreeIfNeeded()
        return Card.cards(in: view)
    }

    private func titles(_ cards: [Card.Contents]) -> [String] { cards.map(\.card.title) }

    /// 3.2.1: General has one card, the app's, with Launch at Login and
    /// Window Behavior; no Shared card.
    func test_3_2_1_generalHasOnlyTheAppCard() throws {
        for app in [host() as ApplicationSuiteAppDelegate, helper()] {
            let general = try cards(.general, in: app)
            XCTAssertEqual(titles(general), [app.appName])
            XCTAssertTrue(general[0].contains("Launch at Login"))
            XCTAssertTrue(general[0].contains("Window Behavior"))
        }
    }

    /// 3.2.2: Accounts has one Shared card holding the hub account.
    func test_3_2_2_accountsSharedCardOnly() throws {
        let hub = FakeAccount(id: "hub", displayName: "Agentic Developer Hub")
        let app = helper(accounts: [hub])
        let accounts = try cards(.accounts, in: app)
        XCTAssertEqual(titles(accounts), [Card.sharedTitle])
        // The hub account is the list's row under the Shared heading (a
        // table row, drawn when shown) and the panel's search word.
        let panel = try XCTUnwrap(app.listedSettingsPanels[.accounts] as? ApplicationSuiteCardPanel)
        let content = try XCTUnwrap(panel.content as? AccountsSettingsPanelViewController)
        XCTAssertTrue(content.registry === app.accounts)
        XCTAssertEqual(content.registry.accounts.map(\.displayName), ["Agentic Developer Hub"])
        XCTAssertTrue(panel.searchKeywords.contains("Agentic Developer Hub"))
    }

    /// 3.2.3: AI Providers has one Shared card over the connections list and editor.
    func test_3_2_3_aiProvidersSharedCardOnly() throws {
        let app = helper()
        let aiCards = try cards(.aiProviders, in: app)
        XCTAssertEqual(titles(aiCards), [Card.sharedTitle])
        let panel = try XCTUnwrap(app.listedSettingsPanels[.aiProviders] as? ApplicationSuiteCardPanel)
        XCTAssertTrue(panel.content is AIPanelViewController)
    }

    /// 3.2.4: a command the toolkit registers in every app is in the Shared card.
    func test_3_2_4_toolkitCommandInSharedCard() throws {
        let keys = try cards(.keyboardShortcuts, in: helper())
        let shared = try XCTUnwrap(keys.first { $0.card == .shared })
        // A command's row label is its title and a colon (KeyCommandRowView).
        XCTAssertTrue(shared.contains("Settings…:"), "\(shared.texts)")
    }

    /// 3.2.5: a command only this app registers is in the app's card only.
    func test_3_2_5_ownCommandInAppCardOnly() throws {
        let keys = try cards(.keyboardShortcuts, in: helper())
        XCTAssertEqual(titles(keys), [Card.sharedTitle, "ADEmail"])
        XCTAssertTrue(keys[1].contains("Compose:"), "\(keys[1].texts)")
        XCTAssertFalse(keys[0].contains("Compose:"), "\(keys[0].texts)")
    }

    /// 3.2.6: no own commands, no app card.
    func test_3_2_6_noOwnCommandsNoAppCard() throws {
        let keys = try cards(.keyboardShortcuts, in: helper(ownCommands: false))
        XCTAssertEqual(titles(keys), [Card.sharedTitle])
    }

    /// 3.2.7: no command in both cards.
    func test_3_2_7_noCommandInBothCards() throws {
        let app = helper()
        let sections = app.keyCommandRegistry.sections
        let split = KeyCommandsSettingsPanelViewController.cardSections(sections, appCardTitle: "ADEmail")
        let ids = split.map { Set($0.sections.flatMap { $0.commands.map(\.id) }) }
        XCTAssertEqual(ids.count, 2)
        XCTAssertTrue(ids[0].isDisjoint(with: ids[1]))
        XCTAssertEqual(ids[0].union(ids[1]), Set(sections.flatMap { $0.commands.map(\.id) }))
    }

    /// 3.2.8: Permissions files each permission by the record: shared ones in
    /// the Shared card, per-app ones in the app's.
    func test_3_2_8_permissionsFollowTheRecord() throws {
        let panel = try XCTUnwrap(
            helper().listedSettingsPanels[.permissions] as? PermissionsSettingsPanelViewController)
        let shared = ApplicationSuitePermissionRecord.shared
        for entry in panel.cardPermissions {
            for permission in entry.permissions {
                XCTAssertEqual(entry.card == .shared, shared.contains(permission), "\(permission)")
            }
        }
        XCTAssertEqual(Set(panel.cardPermissions.flatMap(\.permissions)),
                       Set(ApplicationSuitePermissionRecord.permissions))
    }

    /// 3.2.9: no Shared card when none is shared, no app card when all are;
    /// the walkthrough button stays under the rows it walks.
    func test_3_2_9_permissionsCardsAppearOnlyWhenFilled() throws {
        let all: [AgenticDeveloperHubSDKPermissions.Permission] = [.accessibility, .notifications]
        for (shared, expected) in [(Set<AgenticDeveloperHubSDKPermissions.Permission>(), ["ADEmail"]),
                                   (Set(all), [Card.sharedTitle]),
                                   (Set([.accessibility]), [Card.sharedTitle, "ADEmail"])] {
            let panel = PermissionsSettingsPanelViewController(
                permissions: all, cards: .init(appCardTitle: "ADEmail", shared: shared))
            let view = panel.view
            view.frame = NSRect(x: 0, y: 0, width: 700, height: 600)
            let found = Card.cards(in: view)
            XCTAssertEqual(titles(found), expected)
            for card in found {
                XCTAssertEqual(card.texts.last, "Start Permissions Walkthrough", "\(card.texts)")
            }
        }
    }

    /// 3.2.10: Secrets' Shared card holds the private words and the three
    /// lock settings.
    func test_3_2_10_secretsSharedCardHoldsWordsAndLocks() throws {
        let vault = PrivacyWordsVault(
            store: InMemoryPrivacyWordStore(words: [PrivacyWord(alias: "a", real: "b")]),
            authenticator: UnattendedOwnerAuthenticator())
        let secrets = try cards(.secrets, in: helper(vault: vault))
        let shared = try XCTUnwrap(secrets.first)
        XCTAssertEqual(shared.card, .shared)
        for text in ["Private words: 1 word", SecretsSettingsPanel.showSecretsWindowTitle,
                     "Lock when the app is in the background", "Lock when the Mac sleeps or its screen locks",
                     "Lock after inactivity"] {
            XCTAssertTrue(shared.contains(text), "\(text) not in \(shared.texts)")
        }
    }

    /// 3.2.11: the Debug testing words are in the app's card, not the Shared one.
    func test_3_2_11_testingWordsInAppCard() throws {
        #if DEBUG
        let store = SettingsStore(
            with: InMemorySettingsStorageProvider(), secureSettingsProvider: InMemorySecureSettingsStorageProvider())
        let vault = PrivacyWordsVault(store: InMemoryPrivacyWordStore(), authenticator: UnattendedOwnerAuthenticator())
        PrivacyTestingWords(vault: vault, settings: store).start()
        let secrets = try cards(.secrets, in: helper(vault: vault))
        XCTAssertEqual(titles(secrets), [Card.sharedTitle, "ADEmail"])
        XCTAssertTrue(secrets[1].contains("Use testing words"))
        XCTAssertTrue(secrets[1].contains("Testing words file"))
        XCTAssertFalse(secrets[0].contains("Use testing words"))
        XCTAssertFalse(secrets[0].contains("Testing words file"))
        #else
        throw XCTSkip("testing words are Debug only")
        #endif
    }

    /// 3.2.12: Appearance General is one Shared card; the Menu Bar group is gone.
    func test_3_2_12_appearanceGeneralSharedNoMenuBar() throws {
        let general = try cards(.appearanceGeneral, in: helper())
        XCTAssertEqual(titles(general), [Card.sharedTitle])
        XCTAssertTrue(general[0].contains("Prefer rounded corners"))
        XCTAssertTrue(general[0].contains("Text Size"))
        XCTAssertFalse(general[0].texts.contains { $0.localizedCaseInsensitiveContains("Menu Bar") })
        let panel = try XCTUnwrap(
            helper().listedSettingsPanels[.appearanceGeneral] as? AppearanceSettingsPanelViewController)
        XCTAssertFalse(panel.showsMenuBarGroup)
    }

    /// 3.2.13: Spacing is one Shared card with all ten values.
    func test_3_2_13_spacingSharedCardOnly() throws {
        let spacing = try cards(.spacing, in: helper())
        XCTAssertEqual(titles(spacing), [Card.sharedTitle])
        for group in ["Frame Spacing", "Pane Divider Spacing", "Pane Content Spacing"] {
            XCTAssertTrue(spacing[0].contains(group), group)
        }
        XCTAssertEqual(SharedSettingKeys.spacing.count, 10)
    }

    /// 3.2.14: Themes is one Shared card over the theme list and editor.
    func test_3_2_14_themesSharedCardOnly() throws {
        let app = helper()
        XCTAssertEqual(titles(try cards(.themes, in: app)), [Card.sharedTitle])
        let panel = try XCTUnwrap(app.listedSettingsPanels[.themes] as? ApplicationSuiteCardPanel)
        XCTAssertTrue(panel.content is ThemeSettingsPanelViewController)
    }

    /// 3.2.15: every listed panel whose settings are all shared shows no
    /// app card; walks every listed panel.
    func test_3_2_15_allSharedPanelsHaveNoAppCard() throws {
        let app = helper()
        let ownSettings: Set<ApplicationSuiteSettingsLayout.ListedPanel> = [
            .general, .keyboardShortcuts, .permissions, .secrets
        ]
        XCTAssertEqual(Set(app.listedSettingsPanels.keys), Set(app.settingsLayout.listedPanels))
        for listed in app.settingsLayout.listedPanels where !ownSettings.contains(listed) {
            let found = try cards(listed, in: app)
            XCTAssertFalse(found.isEmpty, "\(listed) shows no card")
            XCTAssertFalse(found.contains { $0.card == .app(app.appName) }, "\(listed) shows an app card")
        }
    }

    /// 3.2.16: the app card's title is the running app's name.
    func test_3_2_16_appCardTitleIsTheAppsName() throws {
        let hostApp = host()
        let helperApp = helper("ADWeb")
        XCTAssertEqual(titles(try cards(.general, in: hostApp)), [suite.host.name])
        XCTAssertEqual(titles(try cards(.general, in: helperApp)), ["ADWeb"])
        XCTAssertEqual(try cards(.keyboardShortcuts, in: helperApp).last?.card, .app("ADWeb"))
    }

    /// 3.2.17: the Shared card is titled "Shared" in every panel and app.
    func test_3_2_17_sharedCardTitleEverywhere() throws {
        XCTAssertEqual(Card.sharedTitle, "Shared")
        for app in [host() as ApplicationSuiteAppDelegate, helper()] {
            for listed in app.settingsLayout.listedPanels {
                for card in try cards(listed, in: app) where card.card == .shared {
                    XCTAssertEqual(card.card.title, "Shared")
                }
            }
        }
    }

    /// 13.2 (a, c): the listed Permissions panel of an app that adds
    /// Automation (Terminal) files it, with Automation (iTerm2), in the
    /// Shared card, and the record lists both.
    func test_13_2_automationOfAnyTargetInTheSharedCard() throws {
        let terminal: AgenticDeveloperHubSDKPermissions.Permission = .automation(targetBundleID: "com.apple.Terminal")
        let iterm: AgenticDeveloperHubSDKPermissions.Permission = .automation(targetBundleID: "com.googlecode.iterm2")
        let shown: [AgenticDeveloperHubSDKPermissions.Permission] = [.accessibility, .notifications, iterm, terminal]
        let plugins = AIPluginManager(
            appName: "ADEmail", suiteAppGroup: nil, environment: scratch.testHomeEnvironment)
        let panels = ApplicationSuiteListedPanels(
            definition: suite, appName: "ADEmail", pluginManager: plugins, permissions: shown)
        let panel = try XCTUnwrap(panels.make(.permissions) as? PermissionsSettingsPanelViewController)
        let sharedCard = panel.cardPermissions.first { $0.card == .shared }?.permissions ?? []
        let appCard = panel.cardPermissions.first { $0.card == .app("ADEmail") }?.permissions ?? []
        XCTAssertEqual(sharedCard, [iterm, terminal])
        XCTAssertEqual(appCard, [.accessibility, .notifications])
        XCTAssertEqual(ApplicationSuitePermissionRecord.unlisted(in: shown), [])
    }
}
