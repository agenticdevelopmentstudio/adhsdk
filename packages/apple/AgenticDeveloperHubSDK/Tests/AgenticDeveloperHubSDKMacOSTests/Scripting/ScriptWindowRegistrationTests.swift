import AppKit
import Testing
@testable import AgenticDeveloperHubSDKMacOS
@testable import AgenticDeveloperHubSDKScripting

/// A feature that owns windows registers them through `AppFeature.scriptWindows`,
/// and `ScriptingRouter.register(_:)` hands them to `ScriptWindows` — the one
/// path every app's features take, so no app registers a window itself.
@Suite("Script window registration", .serialized, .exclusiveAccess(to: .scriptWindows))
@MainActor
struct ScriptWindowRegistrationTests {

    init() { ScriptWindows.reset() }

    /// A value the closures under test read and write after they are made.
    @MainActor
    private final class Box<Value> {
        var value: Value
        init(_ value: Value) { self.value = value }
    }

    /// A feature with the windows it was given.
    private final class WindowedFeature: AppFeature {
        let windows: [ScriptWindow]
        init(_ windows: [ScriptWindow]) {
            self.windows = windows
            super.init()
        }
        override var scriptWindows: [ScriptWindow] { windows }
    }

    private static let closeDescription: NSScriptCommandDescription = {
        NSScriptCommandDescription(
            suiteName: "Test", commandName: "close window",
            dictionary: ["CommandClass": "ScriptCloseWindowCommand", "AppleEventCode": "test",
                         "AppleEventClassCode": "Test"]
        )!
    }()

    /// A window on screen to AppKit and behind the desktop for whoever is
    /// using the machine.
    private func shownWindow() -> NSWindow {
        let window = NSWindow(
            contentRect: NSRect(x: 0, y: 0, width: 200, height: 120),
            styleMask: [.titled, .closable], backing: .buffered, defer: false)
        window.isReleasedWhenClosed = false
        window.sinkBehindDesktop()
        window.orderBack(nil)
        return window
    }

    private func builtWindow() -> NSWindow {
        let window = NSWindow(
            contentRect: NSRect(x: 0, y: 0, width: 200, height: 120),
            styleMask: [.titled, .closable], backing: .buffered, defer: false)
        window.isReleasedWhenClosed = false
        return window
    }

    // MARK: - Registration

    @Test("the router registers every window a feature owns, in its order")
    func routerRegistersFeatureWindows() {
        let feature = WindowedFeature([
            ScriptWindow(name: "notes", window: { nil }, present: {}),
            ScriptWindow(name: "quick-note", window: { nil }, present: {})
        ])
        ScriptingRouter().register(feature)
        #expect(ScriptWindows.names == ["notes", "quick-note"])
    }

    @Test("features' windows follow the order the features are registered in")
    func featuresRegisterInOrder() {
        let router = ScriptingRouter()
        router.register(WindowedFeature([ScriptWindow(name: "settings", window: { nil }, present: {})]))
        router.register(WindowedFeature([ScriptWindow(name: "chat", window: { nil }, present: {})]))
        #expect(ScriptWindows.names == ["settings", "chat"])
        #expect(ScriptWindows.first?.name == "settings")
    }

    @Test("a feature with no windows registers none")
    func featureWithoutWindows() {
        ScriptingRouter().register(WindowedFeature([]))
        #expect(ScriptWindows.names.isEmpty)
    }

    // MARK: - Close

    @Test("with no close given, closing closes the window")
    func defaultCloseClosesTheWindow() {
        let window = shownWindow()
        let entry = ScriptWindow(name: "main", window: { window }, present: {})
        entry.close()
        #expect(!window.isVisible)
    }

    @Test("close window runs the entry's own close and answers from the window")
    func closeCommandUsesTheEntrysClose() {
        let window = shownWindow()
        let closed = Box(0)
        ScriptWindows.register(ScriptWindow(
            name: "main", window: { window }, present: {},
            close: { closed.value += 1; window.orderOut(nil) }))
        let command = ScriptCloseWindowCommand(commandDescription: Self.closeDescription)
        command.directParameter = "main"
        #expect(command.performMain() as? Bool == true)
        #expect(closed.value == 1)
    }

    @Test("close window on a window never built answers true")
    func closeCommandWithNoWindow() {
        ScriptWindows.register(ScriptWindow(name: "main", window: { nil }, present: {}))
        let command = ScriptCloseWindowCommand(commandDescription: Self.closeDescription)
        command.directParameter = "main"
        #expect(command.performMain() as? Bool == true)
    }

    // MARK: - A kind of window

    @Test("a kind's window is the first on screen, else the first built")
    func kindWindowPrefersVisible() {
        let hidden = builtWindow()
        let shown = shownWindow()
        defer { shown.close() }
        let windows = Box([hidden, shown])
        let entry = ScriptWindow.kind("chat", windows: { windows.value }, open: {})
        #expect(entry.window() === shown)
        windows.value = [hidden]
        #expect(entry.window() === hidden)
        windows.value = []
        #expect(entry.window() == nil)
    }

    @Test("closing a kind closes every one on screen")
    func kindCloseClosesAllVisible() {
        let first = shownWindow()
        let second = shownWindow()
        let entry = ScriptWindow.kind("chat", windows: { [first, second] }, open: {})
        entry.close()
        #expect(!first.isVisible)
        #expect(!second.isVisible)
    }

    @Test("opening a kind opens one only when none is on screen")
    func kindPresentOpensOnlyWhenNoneVisible() {
        let opened = Box(0)
        let windows = Box<[NSWindow]>([builtWindow()])
        let entry = ScriptWindow.kind("chat", windows: { windows.value }, open: { opened.value += 1 })
        entry.present()
        #expect(opened.value == 1)
        let shown = shownWindow()
        defer { shown.close() }
        windows.value.append(shown)
        entry.present()
        #expect(opened.value == 1)
    }

    // MARK: - One window

    @Test("a single window's close dismisses it and keeps the controller")
    func singleCloseDismisses() {
        let content = NSViewController()
        content.view = NSView(frame: NSRect(x: 0, y: 0, width: 200, height: 120))
        let controller = SingleWindowController(windowID: "script-window-registration-test",
                                                contentViewController: content)
        let presented = Box(0)
        let entry = ScriptWindow.single("single", controller: { controller }, present: { presented.value += 1 })
        #expect(entry.window() == nil)
        controller.showWindow()
        #expect(entry.window()?.isVisible == true)
        entry.close()
        #expect(entry.window() != nil)
        #expect(entry.window()?.isVisible == false)
        entry.present()
        #expect(presented.value == 1)
    }
}
