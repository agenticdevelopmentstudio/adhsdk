import AgenticDeveloperHubSDKCore
import Foundation

/// The one description of an application suite: a hosting app, the helper
/// apps it embeds (`<Host>.app/Contents/Helpers/<Helper>.app`), an optional
/// daemon, the App Group its apps share and whether they are sandboxed.
///
/// Everything else in the Application Suite feature is built from a
/// definition (the data area, the settings), so a suite's names and ids are
/// spelled once.
///
/// **The bundle id scheme.** The host's bundle id is the suite's id. A
/// helper's and the daemon's bundle id is the host's id, a dot, and the
/// member's name lower-cased in full: ADEmail under
/// `com.agenticdevelopmentstudio.adkitchen` is
/// `com.agenticdevelopmentstudio.adkitchen.ademail`.
/// ``scheme(id:hostName:helperNames:daemonName:appGroupID:isSandboxed:sharedKeychainGroup:daemonDefaultRunMode:)``
/// builds a definition whose members follow it; ``validate()`` checks a
/// definition built from explicit members.
public struct ApplicationSuiteDefinition: Sendable, Hashable {

    /// The Keychain access group the studio's apps share, without the team
    /// prefix the entitlement carries. The default home of a suite's secure
    /// shared settings.
    public static let studioKeychainGroup = SharedGroupAIProviderKeychain.groupName

    /// The suite's id, which is the host's bundle id.
    public let id: String

    /// The hosting app.
    public let host: ApplicationSuiteMember

    /// The helper apps, in the order the suite lists them.
    public let helpers: [ApplicationSuiteMember]

    /// The daemon, when the suite has one.
    public let daemon: ApplicationSuiteMember?

    /// The App Group id the suite's apps share, team prefix included on macOS
    /// (`K2NA732JAX.com.agenticdevelopmentstudio.adkitchen`). Its container is
    /// the suite's data area.
    public let appGroupID: String

    /// Whether the suite's apps run sandboxed.
    public let isSandboxed: Bool

    /// The Keychain access group, without team prefix, that holds the
    /// suite's secure shared settings.
    public let sharedKeychainGroup: String

    /// The daemon's run mode while the suite has stored none: what the
    /// controller, the Daemon panel and the daemon's listener use until the
    /// user picks one.
    public let daemonDefaultRunMode: ApplicationSuiteDaemonRunMode

    /// The bundle ids the suite's apps shipped under before, newest first:
    /// the Keychain services their secrets are still filed under
    /// (`ApplicationSuiteSettings` and an app's own secret store recover
    /// them). Empty for a suite whose apps never had another id.
    public let retiredIdentities: [ApplicationSuiteRetiredIdentity]

    public init(
        id: String,
        host: ApplicationSuiteMember,
        helpers: [ApplicationSuiteMember] = [],
        daemon: ApplicationSuiteMember? = nil,
        appGroupID: String,
        isSandboxed: Bool = false,
        sharedKeychainGroup: String = ApplicationSuiteDefinition.studioKeychainGroup,
        daemonDefaultRunMode: ApplicationSuiteDaemonRunMode = ApplicationSuiteDaemonRunMode.defaultMode,
        retiredIdentities: [ApplicationSuiteRetiredIdentity] = []
    ) {
        self.id = id
        self.host = host
        self.helpers = helpers
        self.daemon = daemon
        self.appGroupID = appGroupID
        self.isSandboxed = isSandboxed
        self.sharedKeychainGroup = sharedKeychainGroup
        self.daemonDefaultRunMode = daemonDefaultRunMode
        self.retiredIdentities = retiredIdentities
    }

    /// A definition whose every member has the bundle id the scheme gives it.
    public static func scheme(
        id: String,
        hostName: String,
        helperNames: [String] = [],
        daemonName: String? = nil,
        appGroupID: String,
        isSandboxed: Bool = false,
        sharedKeychainGroup: String = ApplicationSuiteDefinition.studioKeychainGroup,
        daemonDefaultRunMode: ApplicationSuiteDaemonRunMode = ApplicationSuiteDaemonRunMode.defaultMode,
        retiredIdentities: [ApplicationSuiteRetiredIdentity] = []
    ) -> ApplicationSuiteDefinition {
        ApplicationSuiteDefinition(
            id: id,
            host: ApplicationSuiteMember(name: hostName, bundleIdentifier: id),
            helpers: helperNames.map {
                ApplicationSuiteMember(name: $0, bundleIdentifier: memberBundleIdentifier(name: $0, hostIdentifier: id))
            },
            daemon: daemonName.map {
                ApplicationSuiteMember(
                    name: $0,
                    bundleIdentifier: daemonBundleIdentifier(
                        name: $0, hostIdentifier: id, appGroupID: appGroupID, isSandboxed: isSandboxed))
            },
            appGroupID: appGroupID,
            isSandboxed: isSandboxed,
            sharedKeychainGroup: sharedKeychainGroup,
            daemonDefaultRunMode: daemonDefaultRunMode,
            retiredIdentities: retiredIdentities)
    }

    /// The scheme for a helper or the daemon: the host's id, a dot, and the
    /// member's name lower-cased in full.
    public static func memberBundleIdentifier(name: String, hostIdentifier: String) -> String {
        hostIdentifier + "." + name.lowercased()
    }

    /// The scheme for the daemon: as for a helper, except in a sandboxed
    /// suite, where it is the App Group id, a dot and the name lower-cased.
    /// launchd vends a login item's Mach service under its bundle id, and a
    /// sandboxed app may look up only a Mach service whose name starts with
    /// its App Group id, so a sandboxed daemon's id has to.
    public static func daemonBundleIdentifier(
        name: String, hostIdentifier: String, appGroupID: String, isSandboxed: Bool
    ) -> String {
        if isSandboxed { return appGroupID + "." + name.lowercased() }
        return memberBundleIdentifier(name: name, hostIdentifier: hostIdentifier)
    }

    /// The bundle id the scheme gives the daemon called `name`.
    public func expectedDaemonBundleIdentifier(name: String) -> String {
        Self.daemonBundleIdentifier(name: name, hostIdentifier: id, appGroupID: appGroupID, isSandboxed: isSandboxed)
    }

    /// The Mach service the daemon vends and the apps connect to: its bundle
    /// id, the one name launchd gives a login item. Nil with no daemon.
    public var daemonMachServiceName: String? { daemon?.bundleIdentifier }

    /// The team id the suite's apps are signed by: the App Group id's prefix
    /// before its first dot (`K2NA732JAX`), or nil when it has none of the
    /// team-id shape (ten upper-case letters and digits).
    public var teamIdentifier: String? {
        guard let prefix = appGroupID.split(separator: ".").first, prefix.count == 10,
              prefix.allSatisfy({ $0.isUppercase || $0.isNumber }) else { return nil }
        return String(prefix)
    }

    /// The bundle id the scheme gives the host: the suite's id.
    public var expectedHostBundleIdentifier: String { id }

    /// The bundle id the scheme gives a helper or the daemon named `name`.
    public func expectedBundleIdentifier(forMemberNamed name: String) -> String {
        Self.memberBundleIdentifier(name: name, hostIdentifier: id)
    }

    /// The apps of the suite, the host first, then the helpers. Each has a
    /// folder of its own in the data area; the daemon is not an app.
    public var apps: [ApplicationSuiteMember] { [host] + helpers }

    /// Every retired bundle id of the suite's apps, newest first, each once.
    public var retiredBundleIdentifiers: [String] {
        var seen: Set<String> = []
        return retiredIdentities.map(\.bundleIdentifier).filter { seen.insert($0).inserted }
    }

    /// The retired bundle ids of the app called `name`, newest first.
    public func retiredBundleIdentifiers(ofApp name: String) -> [String] {
        retiredIdentities.filter { $0.appName == name }.map(\.bundleIdentifier)
    }

    /// Every member: the apps, then the daemon when there is one.
    public var members: [ApplicationSuiteMember] { apps + (daemon.map { [$0] } ?? []) }

    /// The member called `name`, or nil.
    public func member(named name: String) -> ApplicationSuiteMember? {
        members.first { $0.name == name }
    }

    /// Checks every member's bundle id against the scheme, exactly (an id
    /// that is right but for its letter case is wrong). Throws one error
    /// naming every member whose id does not follow it, and none whose id
    /// does.
    public func validate() throws {
        var mismatches: [ApplicationSuiteDefinitionError.Mismatch] = []
        if host.bundleIdentifier != expectedHostBundleIdentifier {
            mismatches.append(.init(
                role: .host, name: host.name,
                expected: expectedHostBundleIdentifier, found: host.bundleIdentifier))
        }
        for helper in helpers {
            let expected = expectedBundleIdentifier(forMemberNamed: helper.name)
            if helper.bundleIdentifier != expected {
                mismatches.append(.init(
                    role: .helper, name: helper.name, expected: expected, found: helper.bundleIdentifier))
            }
        }
        if let daemon {
            let expected = expectedDaemonBundleIdentifier(name: daemon.name)
            if daemon.bundleIdentifier != expected {
                mismatches.append(.init(
                    role: .daemon, name: daemon.name, expected: expected, found: daemon.bundleIdentifier))
            }
        }
        if !mismatches.isEmpty {
            throw ApplicationSuiteDefinitionError(mismatches: mismatches)
        }
    }
}

// MARK: - A definition spelled in the bundle

extension ApplicationSuiteDefinition {

    /// The Info.plist keys a suite app's bundle spells its suite with, so the
    /// project file is the one place a suite's names and ids are written
    /// (each target's Info.plist reads them from build settings) and every
    /// app of the suite reads the same definition from its own bundle.
    public enum InfoKey {
        /// The suite's id, the host's bundle id.
        public static let identifier = "ApplicationSuiteIdentifier"
        /// The host's name.
        public static let hostName = "ApplicationSuiteHostName"
        /// The helpers' names, comma-separated, in the suite's order.
        public static let helperNames = "ApplicationSuiteHelperNames"
        /// The App Group id, team prefix included; also what puts the app's
        /// folder in the suite's data area (`AppStorageLocation`).
        public static let appGroupIdentifier = AppStorageLocation.suiteAppGroupInfoKey
        /// The daemon's name; absent or empty: the suite has no daemon.
        public static let daemonName = "ApplicationSuiteDaemonName"
        /// The daemon's default run mode, `at-login` or `while-apps-run`;
        /// absent or unknown: `ApplicationSuiteDaemonRunMode.defaultMode`.
        public static let daemonRunMode = "ApplicationSuiteDaemonRunMode"
        /// The bundle ids the suite's apps shipped under before, newest
        /// first, as comma-separated `<App>=<bundle id>` entries
        /// (`ApplicationSuiteRetiredIdentity.parse`); absent: none.
        public static let retiredIdentifiers = "ApplicationSuiteRetiredIdentifiers"
        /// Whether the suite's apps run sandboxed: `YES`, `true` or `1` (or a
        /// Boolean); absent or anything else: not sandboxed. A sandboxed
        /// suite's daemon id, and so its Mach service, is
        /// `<App Group id>.<name lower-cased>`.
        public static let sandboxed = "ApplicationSuiteSandboxed"
    }

    /// The definition an Info.plist spells with ``InfoKey``, every member's
    /// bundle id given by the scheme; nil when the dictionary names no suite
    /// (no id, host name or App Group), as a standalone app's does.
    public init?(infoDictionary: [String: Any]) {
        func text(_ key: String) -> String? {
            let value = (infoDictionary[key] as? String ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
            return value.isEmpty ? nil : value
        }
        func flag(_ key: String) -> Bool {
            switch infoDictionary[key] {
            case let value as Bool: value
            case let value as String:
                ["yes", "true", "1"].contains(value.trimmingCharacters(in: .whitespaces).lowercased())
            default: false
            }
        }
        guard let id = text(InfoKey.identifier), let hostName = text(InfoKey.hostName),
              let appGroupID = text(InfoKey.appGroupIdentifier) else { return nil }
        let helpers = (text(InfoKey.helperNames) ?? "")
            .split(separator: ",")
            .map { $0.trimmingCharacters(in: .whitespaces) }
            .filter { !$0.isEmpty }
        self = .scheme(
            id: id, hostName: hostName, helperNames: helpers, daemonName: text(InfoKey.daemonName),
            appGroupID: appGroupID,
            isSandboxed: flag(InfoKey.sandboxed),
            daemonDefaultRunMode: ApplicationSuiteDaemonRunMode(stored: text(InfoKey.daemonRunMode)),
            retiredIdentities: ApplicationSuiteRetiredIdentity.parse(text(InfoKey.retiredIdentifiers) ?? ""))
    }

    /// The running bundle's suite (``init(infoDictionary:)``), or nil.
    public static var mainBundle: ApplicationSuiteDefinition? {
        ApplicationSuiteDefinition(infoDictionary: RunningAppBundle.current.infoDictionary ?? [:])
    }

    /// The suite of the nearest app bundle enclosing `executableURL`, read
    /// from that app's `Contents/Info.plist`: for a command-line tool at
    /// `<App>.app/Contents/Helpers/<cli>` (a symbolic link to it, as in
    /// `~/.local/bin`, is followed first). Nil when no `.app` encloses it or
    /// its Info.plist names no suite.
    public static func enclosingApp(of executableURL: URL) -> ApplicationSuiteDefinition? {
        var url = executableURL.resolvingSymlinksInPath().standardizedFileURL.deletingLastPathComponent()
        while url.path != "/", !url.path.isEmpty {
            if url.pathExtension == "app" {
                let plist = url.appendingPathComponent("Contents/Info.plist", isDirectory: false)
                guard let data = try? Data(contentsOf: plist),
                      let info = try? PropertyListSerialization.propertyList(from: data, format: nil)
                          as? [String: Any] else { return nil }
                return ApplicationSuiteDefinition(infoDictionary: info)
            }
            url = url.deletingLastPathComponent()
        }
        return nil
    }
}
