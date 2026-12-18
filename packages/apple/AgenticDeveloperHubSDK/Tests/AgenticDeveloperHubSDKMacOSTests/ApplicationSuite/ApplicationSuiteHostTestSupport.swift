import AppKit
import AgenticDeveloperHubSDKMacOS
import Foundation

/// A host bundle on disk for one test: `<root>/Host.app` with a
/// `Contents/Helpers/<Name>.app` (an `Info.plist` naming it) per helper
/// asked for. No executable: the tests launch through a fake.
struct FakeHostBundle {
    let root: URL
    let url: URL

    init(helpers: [String], displayNames: [String: String] = [:], extraApps: [String] = []) throws {
        root = FileManager.default.temporaryDirectory
            .appendingPathComponent("ApplicationSuiteHostTests-\(UUID().uuidString)", isDirectory: true)
        url = root.appendingPathComponent("Host.app", isDirectory: true)
        try FileManager.default.createDirectory(
            at: url.appendingPathComponent("Contents", isDirectory: true), withIntermediateDirectories: true)
        for name in helpers + extraApps {
            try Self.makeApp(
                at: url.appendingPathComponent("Contents/Helpers/\(name).app", isDirectory: true),
                name: name, displayName: displayNames[name])
        }
    }

    static func makeApp(at url: URL, name: String, displayName: String?, version: String? = nil) throws {
        let contents = url.appendingPathComponent("Contents", isDirectory: true)
        try FileManager.default.createDirectory(at: contents, withIntermediateDirectories: true)
        var info: [String: Any] = ["CFBundleName": name, "CFBundleIdentifier": "test.\(name.lowercased())"]
        if let displayName { info["CFBundleDisplayName"] = displayName }
        if let version { info["CFBundleShortVersionString"] = version }
        let data = try PropertyListSerialization.data(fromPropertyList: info, format: .xml, options: 0)
        try data.write(to: contents.appendingPathComponent("Info.plist"))
    }

    func helperURL(_ name: String) -> URL {
        url.appendingPathComponent("Contents/Helpers/\(name).app", isDirectory: true)
    }

    func remove() {
        try? FileManager.default.removeItem(at: root)
    }
}

/// A process table the tests control: which pids run from which bundle URL,
/// what was opened and terminated, and which pids ignore a terminate.
@MainActor
final class FakeProcessControl: ApplicationSuiteProcessControl {

    /// The running processes, each with its bundle URL's path.
    private(set) var processes: [pid_t: String] = [:]
    private(set) var opened: [(url: URL, environment: [String: String], arguments: [String])] = []
    private(set) var terminated: [pid_t] = []
    var ignoresTerminate: Set<pid_t> = []
    /// How long an open takes, to let two launches overlap.
    var openDelay: Duration = .zero
    private var nextPID: pid_t = 1000

    /// Puts a process running from `url` in the table and returns its pid.
    @discardableResult
    func addRunning(at url: URL) -> pid_t {
        nextPID += 1
        processes[nextPID] = Self.key(url)
        return nextPID
    }

    func runningProcesses(at url: URL) -> [pid_t] {
        processes.filter { $0.value == Self.key(url) }.map(\.key).sorted()
    }

    func openApplication(at url: URL, environment: [String: String], arguments: [String]) async throws -> pid_t {
        opened.append((url, environment, arguments))
        if openDelay != .zero { try await Task.sleep(for: openDelay) }
        return addRunning(at: url)
    }

    func terminate(_ pid: pid_t) -> Bool {
        terminated.append(pid)
        guard processes[pid] != nil, !ignoresTerminate.contains(pid) else { return false }
        processes[pid] = nil
        return true
    }

    func isRunning(_ pid: pid_t) -> Bool { processes[pid] != nil }

    static func key(_ url: URL) -> String { url.standardizedFileURL.path }
}

/// Records the launch failures a menu showed, in place of an alert.
@MainActor
final class RecordingLaunchFailurePresenter: ApplicationSuiteLaunchFailurePresenting {
    private(set) var presented: [(helperName: String, error: any Error)] = []

    func presentLaunchFailure(helperName: String, error: any Error) {
        presented.append((helperName, error))
    }
}

/// Records what the presentation asked of the status bar.
@MainActor
final class FakeStatusItemHost: ApplicationSuiteStatusItemHost {
    private(set) var shownImages: [NSImage] = []
    private(set) var createCount = 0
    private(set) var removeCount = 0
    private(set) var menu: NSMenu?
    private(set) var isShown = false

    /// A real `NSStatusItem` is never made in a test; the presentation only
    /// reads this to know whether one is shown.
    var statusItem: NSStatusItem? { nil }

    func show(image: NSImage, menu: NSMenu) {
        if !isShown { createCount += 1 }
        isShown = true
        shownImages.append(image)
        self.menu = menu
    }

    func remove() {
        if isShown { removeCount += 1 }
        isShown = false
    }

    var currentImage: NSImage? { isShown ? shownImages.last : nil }
}

/// The switches and icon kept in memory.
@MainActor
final class InMemoryHostPresentationStore: ApplicationSuiteHostPresentationStore {
    var showsInDock: Bool?
    var showsInMenuBar: Bool?
    var menuBarIconID: String?

    init(showsInDock: Bool? = nil, showsInMenuBar: Bool? = nil, menuBarIconID: String? = nil) {
        self.showsInDock = showsInDock
        self.showsInMenuBar = showsInMenuBar
        self.menuBarIconID = menuBarIconID
    }
}

/// The Kitchen's two menu bar icons, as plain images.
@MainActor
enum GlobalMenuFixture {
    static let colour = NSImage(size: NSSize(width: 18, height: 18))
    static let singleColour = NSImage(size: NSSize(width: 18, height: 18))

    static func menu(iconCount: Int = 2) -> ApplicationSuiteGlobalMenu {
        let icons = [
            ApplicationSuiteMenuBarIcon(id: "colour", name: "Colour", image: colour, isTemplate: false),
            ApplicationSuiteMenuBarIcon(
                id: "single-colour", name: "Single colour", image: singleColour, isTemplate: true),
            ApplicationSuiteMenuBarIcon(id: "third", name: "Third", image: NSImage(), isTemplate: true)
        ]
        return ApplicationSuiteGlobalMenu(icons: Array(icons.prefix(iconCount)))
    }

    /// A presentation over fakes, with the policy it asks for recorded.
    static func presentation(
        store: InMemoryHostPresentationStore = InMemoryHostPresentationStore(),
        statusItems: FakeStatusItemHost = FakeStatusItemHost(),
        iconCount: Int = 2,
        policies: PolicyRecorder = PolicyRecorder()
    ) -> ApplicationSuiteHostPresentation {
        ApplicationSuiteHostPresentation(
            globalMenu: menu(iconCount: iconCount), store: store, statusItemHost: statusItems,
            applyActivationPolicy: { policies.policies.append($0) }, makeMenu: { NSMenu() })
    }
}

/// The activation policies a presentation asked for.
@MainActor
final class PolicyRecorder {
    var policies: [NSApplication.ActivationPolicy] = []
    var last: NSApplication.ActivationPolicy? { policies.last }
}

/// Every descendant of `view` (itself included) with this accessibility identifier.
@MainActor
func descendants(of view: NSView, identifier: String) -> [NSView] {
    var found: [NSView] = view.accessibilityIdentifier() == identifier ? [view] : []
    for subview in view.subviews {
        found += descendants(of: subview, identifier: identifier)
    }
    return found
}

/// Every accessibility identifier under `view`.
@MainActor
func allIdentifiers(under view: NSView) -> [String] {
    let own = view.accessibilityIdentifier()
    return (own.isEmpty ? [] : [own]) + view.subviews.flatMap(allIdentifiers(under:))
}
