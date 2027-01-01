import Foundation
import XCTest

/// Rules the engine's sources and its macOS UI keep, read from the files
/// themselves: the engine is daemon-safe (no UI framework), and
/// `ClaudeAuthStore` reaches the keychain only through the engine.
final class ClaudeAccountsSourceRulesTests: XCTestCase {

    /// The SDK directory: the nearest ancestor of this file holding project.yml.
    private static let sdk: URL = {
        var dir = URL(fileURLWithPath: #filePath).deletingLastPathComponent()
        while dir.path != "/" {
            if FileManager.default.fileExists(atPath: dir.appendingPathComponent("project.yml").path) { return dir }
            dir.deleteLastPathComponent()
        }
        fatalError("no project.yml above \(#filePath)")
    }()

    private static let engineDirectory = sdk.appendingPathComponent("ClaudeAccounts", isDirectory: true)
    private static let authStore = sdk.appendingPathComponent("macOS/Features/ClaudeAccounts/ClaudeAuthStore.swift")

    private func read(_ url: URL) throws -> String { try String(contentsOf: url, encoding: .utf8) }

    /// Every `.swift` file anywhere under `directory`.
    private func swiftFiles(under directory: URL) -> [URL] {
        let walker = FileManager.default.enumerator(at: directory, includingPropertiesForKeys: nil)
        return (walker?.allObjects as? [URL] ?? []).filter { $0.pathExtension == "swift" }
    }

    /// `name:`'s block in project.yml's `targets:` — its lines up to the next
    /// two-space-indented key.
    private func targetBlock(_ name: String) throws -> String {
        let lines = try read(Self.sdk.appendingPathComponent("project.yml")).components(separatedBy: "\n")
        guard let start = lines.firstIndex(of: "  \(name):") else { return "" }
        let rest = lines[(start + 1)...].prefix { $0.isEmpty || $0.hasPrefix("   ") }
        return rest.joined(separator: "\n")
    }

    /// The modules a source imports, however the import is written:
    /// indented, `@testable`, `@preconcurrency`, `public`, or `import struct X.Y`.
    static func importedModules(in source: String) -> Set<String> {
        let pattern = #"^\s*(?:@\w+\s+)*(?:(?:public|internal|private|fileprivate|package)\s+)?import\s+"#
            + #"(?:(?:struct|class|enum|protocol|typealias|func|let|var)\s+)?([A-Za-z_][A-Za-z0-9_]*)"#
        let regex = try? NSRegularExpression(pattern: pattern, options: [.anchorsMatchLines])
        let range = NSRange(source.startIndex..., in: source)
        return Set(regex?.matches(in: source, range: range).compactMap {
            Range($0.range(at: 1), in: source).map { String(source[$0]) }
        } ?? [])
    }

    // MARK: - The engine

    func testEngineIsAnAdhsdkFrameworkTarget() throws {
        let block = try targetBlock("AgenticDeveloperHubSDKClaudeAccounts")
        XCTAssertTrue(block.contains("type: framework"), block)
        XCTAssertTrue(block.contains("- ClaudeAccounts"), block)
    }

    func testEngineSourcesImportNoUIFramework() throws {
        for file in swiftFiles(under: Self.engineDirectory) {
            let modules = Self.importedModules(in: try read(file))
            for banned in ["AppKit", "SwiftUI", "Combine"] {
                XCTAssertFalse(modules.contains(banned), "\(file.lastPathComponent) imports \(banned)")
            }
        }
    }

    func testEverySourceDirectoryOfTheEngineIsScanned() throws {
        // The scan walks the whole target directory, so a nested folder counts:
        // every file the target compiles is one the scan sees.
        let scanned = Set(swiftFiles(under: Self.engineDirectory).map(\.lastPathComponent))
        XCTAssertTrue(scanned.contains("ClaudeAccountEngine.swift"))
        XCTAssertTrue(scanned.contains("ClaudeCredentialLock.swift"))
        let block = try targetBlock("AgenticDeveloperHubSDKClaudeAccounts")
        let sources = block.components(separatedBy: "\n")
            .filter { $0.trimmingCharacters(in: .whitespaces).hasPrefix("- ") && !$0.contains("target:") }
            .map { $0.trimmingCharacters(in: .whitespaces).dropFirst(2).trimmingCharacters(in: .whitespaces) }
            .filter { !$0.contains("SwiftLint") }
        XCTAssertEqual(sources, ["ClaudeAccounts"], "the engine compiles a directory the scan does not walk")
    }

    func testIndentedAndAttributedImportsCount() {
        let source = """
            import Foundation
                import AppKit
            @preconcurrency import SwiftUI
            @_exported public import Combine
            import struct Darwin.size_t
            // import UIKit
            """
        XCTAssertEqual(
            Self.importedModules(in: source), ["Foundation", "AppKit", "SwiftUI", "Combine", "Darwin"])
    }

    func testEngineTargetDependsOnlyOnTheFoundationFramework() throws {
        let dependencies = try targetBlock("AgenticDeveloperHubSDKClaudeAccounts")
            .components(separatedBy: "\n").filter { $0.contains("target:") }
            .map { $0.components(separatedBy: "target:")[1].trimmingCharacters(in: .whitespaces) }
        XCTAssertEqual(dependencies, ["AgenticDeveloperHubSDK-macOS"])
    }

    func testEngineSourcesImportNoCore() throws {
        for file in swiftFiles(under: Self.engineDirectory) {
            let modules = Self.importedModules(in: try read(file))
            XCTAssertFalse(
                modules.contains("AgenticDeveloperHubSDKCore"), "\(file.lastPathComponent) imports Core")
        }
    }

    /// The engine names no Stenographer bundle or service identifier: the only
    /// form allowed is the team-prefixed keychain access group.
    func testEngineNamesNoBareStenographerIdentifier() throws {
        let identifier = "com.agenticdevelopmentstudio." + "stenographer"
        for file in swiftFiles(under: Self.engineDirectory) {
            let text = try read(file).replacingOccurrences(of: "K2NA732JAX." + identifier, with: "")
            XCTAssertFalse(text.contains(identifier), "\(file.lastPathComponent) names \(identifier)")
        }
    }

    // MARK: - Preferences

    /// Every way to reach a preference from Swift, by what it is called.
    static func preferenceUses(in source: String) -> [String] {
        ["UserDefaults", "CFPreferences", "@AppStorage", "NSUbiquitousKeyValueStore"].filter(source.contains)
    }

    /// The engine, the command and the foundation framework's account sources
    /// keep nothing in preferences: a mark or an account there could be changed
    /// by any program, and would outlive the keychain item it is about.
    func testTheAccountCodeUsesNoPreferences() throws {
        for directory in [
            "ClaudeAccounts", "ClaudeAccountsCLI", "SDK/Sources/ClaudeAccounts", "SDK/Sources/ClaudeAuth"
        ] {
            let files = swiftFiles(under: Self.sdk.appendingPathComponent(directory, isDirectory: true))
            XCTAssertFalse(files.isEmpty, "nothing to scan in \(directory)")
            for file in files {
                XCTAssertEqual(Self.preferenceUses(in: try read(file)), [], file.lastPathComponent)
            }
        }
    }

    func testEachWayToAPreferenceIsFound() {
        for line in [
            "UserDefaults.standard.set(true, forKey: key)", "let store = UserDefaults(suiteName: name)",
            "CFPreferencesSetAppValue(key, value, app)", "@AppStorage(\"mark\") var mark = false",
            "NSUbiquitousKeyValueStore.default.set(mark, forKey: key)"
        ] {
            XCTAssertEqual(Self.preferenceUses(in: line).count, 1, line)
        }
    }

    // MARK: - ClaudeAuthStore

    func testAuthStoreHasNoSecItemCall() throws {
        let source = try read(Self.authStore)
        XCTAssertFalse(source.contains("SecItem"))
        XCTAssertFalse(source.contains("kSec"))
    }

    func testAuthStoreHasNoKeychainStoreCall() throws {
        XCTAssertFalse(try read(Self.authStore).contains("ClaudeAccountKeychainStore"))
    }

    func testAuthStoreMutationsCallTheEngine() throws {
        let source = try read(Self.authStore)
        for call in [
            "engine.saveToken(", "engine.saveLogin(", "engine.switchTo(", "engine.forget(", "engine.listing("
        ] {
            XCTAssertTrue(source.contains(call), "ClaudeAuthStore makes no \(call) call")
        }
    }
}
