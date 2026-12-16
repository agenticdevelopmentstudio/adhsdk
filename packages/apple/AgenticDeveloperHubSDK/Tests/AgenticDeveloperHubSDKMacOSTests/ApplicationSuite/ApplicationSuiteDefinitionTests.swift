import AgenticDeveloperHubSDKCore
import XCTest
@testable import AgenticDeveloperHubSDKMacOS

/// Criterion 1.1: a suite is described once, by `ApplicationSuiteDefinition`,
/// and its bundle ids follow the scheme. One test per case of the phase's
/// case list (1.1.1 to 1.1.15; 1.1.16 is this class passing).
final class ApplicationSuiteDefinitionTests: XCTestCase {

    private let hostID = ApplicationSuiteFixture.suiteID

    private func member(_ name: String, _ id: String) -> ApplicationSuiteMember {
        ApplicationSuiteMember(name: name, bundleIdentifier: id)
    }

    private func definition(
        helpers: [ApplicationSuiteMember], daemon: ApplicationSuiteMember? = nil
    ) -> ApplicationSuiteDefinition {
        ApplicationSuiteDefinition(
            id: hostID, host: member(ApplicationSuiteFixture.hostName, hostID),
            helpers: helpers, daemon: daemon, appGroupID: ApplicationSuiteFixture.groupID)
    }

    private func validationError(_ definition: ApplicationSuiteDefinition) -> ApplicationSuiteDefinitionError? {
        do {
            try definition.validate()
            return nil
        } catch let error as ApplicationSuiteDefinitionError {
            return error
        } catch {
            XCTFail("unexpected error \(error)")
            return nil
        }
    }

    /// 1.1.1: the type lives in `macOS/Features/ApplicationSuite/` and is the
    /// one place a suite is described: no other toolkit source declares it.
    func test_1_1_1_definitionTypeLivesInApplicationSuiteFolderAlone() throws {
        let package = URL(fileURLWithPath: #filePath)
            .deletingLastPathComponent().deletingLastPathComponent()
            .deletingLastPathComponent().deletingLastPathComponent()
        let home = package.appendingPathComponent("macOS/Features/ApplicationSuite/ApplicationSuiteDefinition.swift")
        XCTAssertTrue(FileManager.default.fileExists(atPath: home.path), home.path)
        let enumerator = try XCTUnwrap(FileManager.default.enumerator(at: package, includingPropertiesForKeys: nil))
        var declaring: [String] = []
        for case let file as URL in enumerator where file.pathExtension == "swift" && !file.path.contains("/Tests/") {
            let text = (try? String(contentsOf: file, encoding: .utf8)) ?? ""
            let declares = text.contains("struct ApplicationSuiteDefinition:")
                || text.contains("struct ApplicationSuiteDefinition ")
            if declares {
                declaring.append(file.path)
            }
        }
        XCTAssertEqual(declaring, [home.path])
    }

    /// 1.1.2: every part a definition names reads back unchanged.
    func test_1_1_2_definitionNamesEveryPartReadableBack() {
        let email = member("ADEmail", hostID + ".ademail")
        let daemon = member("adhd", hostID + ".adhd")
        let host = member(ApplicationSuiteFixture.hostName, hostID)
        let suite = ApplicationSuiteDefinition(
            id: hostID, host: host, helpers: [email], daemon: daemon,
            appGroupID: ApplicationSuiteFixture.groupID, isSandboxed: true)
        XCTAssertEqual(suite.id, hostID)
        XCTAssertEqual(suite.host, host)
        XCTAssertEqual(suite.helpers, [email])
        XCTAssertEqual(suite.daemon, daemon)
        XCTAssertEqual(suite.appGroupID, ApplicationSuiteFixture.groupID)
        XCTAssertTrue(suite.isSandboxed)
        XCTAssertEqual(suite.sharedKeychainGroup, "com.agenticdevelopmentstudio.shared")
    }

    /// 1.1.3 (a): the host's bundle id is the suite's id.
    func test_1_1_3_hostBundleIDIsSuiteID() {
        let suite = ApplicationSuiteFixture.definition()
        XCTAssertEqual(suite.expectedHostBundleIdentifier, hostID)
        XCTAssertEqual(suite.host.bundleIdentifier, hostID)
    }

    /// 1.1.4 (b): a helper's id is the host's id, a dot, and its name lower-cased.
    func test_1_1_4_helperBundleIDIsHostDotLowercasedName() {
        let suite = ApplicationSuiteFixture.definition(helpers: ["ADEmail"])
        XCTAssertEqual(suite.helpers.first?.bundleIdentifier, "com.agenticdevelopmentstudio.adkitchen.ademail")
        XCTAssertEqual(
            suite.expectedBundleIdentifier(forMemberNamed: "ADEmail"), "com.agenticdevelopmentstudio.adkitchen.ademail")
    }

    /// 1.1.5 (b): a mixed-case name is lower-cased in full.
    func test_1_1_5_mixedCaseHelperNameIsLowercasedInFull() {
        let suite = ApplicationSuiteFixture.definition(helpers: ["ADEmail", "ADWeb"])
        XCTAssertEqual(suite.helpers.map(\.bundleIdentifier), [hostID + ".ademail", hostID + ".adweb"])
        XCTAssertTrue(suite.helpers.allSatisfy { $0.bundleIdentifier == $0.bundleIdentifier.lowercased() })
    }

    /// 1.1.6 (c): the daemon's id is the host's id, a dot, and its name lower-cased.
    func test_1_1_6_daemonBundleIDIsHostDotLowercasedName() {
        let suite = ApplicationSuiteFixture.definition(daemon: "ADHD")
        XCTAssertEqual(suite.daemon?.bundleIdentifier, hostID + ".adhd")
    }

    /// 1.1.7 (d): one helper off the scheme fails, naming it.
    func test_1_1_7_helperOffSchemeFailsNamingHelper() {
        let suite = definition(helpers: [member("ADEmail", "com.example.ademail")])
        let error = validationError(suite)
        XCTAssertEqual(error?.memberNames, ["ADEmail"])
        XCTAssertEqual(error?.mismatches.first?.role, .helper)
        XCTAssertTrue(error?.description.contains("ADEmail") ?? false)
    }

    /// 1.1.8 (d): of several helpers, only the wrong one is named.
    func test_1_1_8_onlyWrongHelperIsNamedAmongSeveral() {
        let suite = definition(helpers: [
            member("ADWeb", hostID + ".adweb"),
            member("ADEmail", "com.example.ademail"),
            member("ADNotes", hostID + ".adnotes")
        ])
        let error = validationError(suite)
        XCTAssertEqual(error?.memberNames, ["ADEmail"])
        XCTAssertFalse(error?.description.contains("ADWeb") ?? true)
        XCTAssertFalse(error?.description.contains("ADNotes") ?? true)
    }

    /// 1.1.9 (d): an id that differs only by letter case fails.
    func test_1_1_9_caseOnlyDifferenceFailsValidation() {
        let suite = definition(helpers: [member("ADEmail", hostID + ".ADEmail")])
        XCTAssertEqual(validationError(suite)?.memberNames, ["ADEmail"])
    }

    /// 1.1.10 (d): today's sibling id, under another prefix, fails.
    func test_1_1_10_helperUnderAnotherPrefixFailsValidation() {
        let suite = definition(helpers: [member("ADEmail", "com.agenticdevelopmentstudio.ademail")])
        XCTAssertEqual(validationError(suite)?.memberNames, ["ADEmail"])
    }

    /// 1.1.11: a daemon off the scheme fails, naming the daemon.
    func test_1_1_11_daemonOffSchemeFailsNamingDaemon() {
        let suite = definition(helpers: [], daemon: member("adhd", "com.agentic-cookbook.adhd"))
        let error = validationError(suite)
        XCTAssertEqual(error?.memberNames, ["adhd"])
        XCTAssertEqual(error?.mismatches.first?.role, .daemon)
    }

    /// 1.1.12 (e): no daemon is valid.
    func test_1_1_12_definitionWithoutDaemonValidates() {
        let suite = ApplicationSuiteFixture.definition()
        XCTAssertNil(suite.daemon)
        XCTAssertNoThrow(try suite.validate())
    }

    /// 1.1.13 (e): a daemon is allowed too.
    func test_1_1_13_definitionWithDaemonValidates() {
        let suite = ApplicationSuiteFixture.definition(daemon: "adhd")
        XCTAssertNotNil(suite.daemon)
        XCTAssertNoThrow(try suite.validate())
    }

    /// 1.1.14: a host-only suite validates.
    func test_1_1_14_definitionWithZeroHelpersValidates() {
        let suite = ApplicationSuiteFixture.definition(helpers: [])
        XCTAssertTrue(suite.helpers.isEmpty)
        XCTAssertNoThrow(try suite.validate())
    }

    /// 1.1.15: sandboxed and unsandboxed both validate and report their flag.
    func test_1_1_15_sandboxedAndUnsandboxedBothValidateAndReportFlag() {
        let sandboxed = ApplicationSuiteFixture.definition(sandboxed: true)
        let open = ApplicationSuiteFixture.definition(sandboxed: false)
        XCTAssertNoThrow(try sandboxed.validate())
        XCTAssertNoThrow(try open.validate())
        XCTAssertTrue(sandboxed.isSandboxed)
        XCTAssertFalse(open.isSandboxed)
    }

    /// 8.5 (phase 8 review, finding 5): an Info.plist can spell a sandboxed
    /// suite, whose daemon's Mach service is then `<App Group id>.<name>`;
    /// without the key the suite is not sandboxed.
    func test_8_5_k_infoDictionarySpellsSandboxedSuite() throws {
        let base: [String: Any] = [
            ApplicationSuiteDefinition.InfoKey.identifier: "com.agenticdevelopmentstudio.samplesuitesandboxed",
            ApplicationSuiteDefinition.InfoKey.hostName: "SampleSuiteSandboxed",
            ApplicationSuiteDefinition.InfoKey.appGroupIdentifier:
                "K2NA732JAX.com.agenticdevelopmentstudio.samplesuite",
            ApplicationSuiteDefinition.InfoKey.daemonName: "SampleSandboxedDaemon"
        ]
        XCTAssertEqual(ApplicationSuiteDefinition.InfoKey.sandboxed, "ApplicationSuiteSandboxed")
        let open = try XCTUnwrap(ApplicationSuiteDefinition(infoDictionary: base))
        XCTAssertFalse(open.isSandboxed)
        XCTAssertEqual(
            open.daemonMachServiceName, "com.agenticdevelopmentstudio.samplesuitesandboxed.samplesandboxeddaemon")
        for value: Any in ["YES", "true", "1", true] {
            var info = base
            info[ApplicationSuiteDefinition.InfoKey.sandboxed] = value
            let sandboxed = try XCTUnwrap(ApplicationSuiteDefinition(infoDictionary: info))
            XCTAssertTrue(sandboxed.isSandboxed, "\(value)")
            XCTAssertEqual(
                sandboxed.daemonMachServiceName,
                "K2NA732JAX.com.agenticdevelopmentstudio.samplesuite.samplesandboxeddaemon")
            XCTAssertNoThrow(try sandboxed.validate())
        }
        var notSandboxed = base
        notSandboxed[ApplicationSuiteDefinition.InfoKey.sandboxed] = "NO"
        XCTAssertFalse(try XCTUnwrap(ApplicationSuiteDefinition(infoDictionary: notSandboxed)).isSandboxed)
    }
}
