import AgenticDeveloperHubSDKCore
import AppKit

/// A browser command's target: the tab a script names, as a `browser tab`
/// specifier or its id, or the front browser window's selected tab when it
/// names none.
@MainActor
enum BrowserCommandTarget {

    static let unavailable = "This app has no web browser."

    /// The tab `reference` names; nil when it names one that is not open.
    static func tab(_ reference: Any?) -> ScriptableBrowserTab? {
        var reference = ScriptDescriptorValue.decode(reference)
        if let specifier = reference as? NSScriptObjectSpecifier {
            reference = specifier.objectsByEvaluatingSpecifier
                ?? (specifier as? NSUniqueIDSpecifier)?.uniqueID
        }
        if let list = reference as? [Any], list.count == 1 { reference = list[0] }
        switch reference {
        case nil, is NSNull:
            guard let window = BrowserScripting.frontWindow() else { return nil }
            return ScriptableBrowserTab(tabID: window.pane.activeTabID, window: window)
        case let tab as ScriptableBrowserTab:
            return tab.isOpen ? tab : nil
        case let window as ScriptableBrowserWindow:
            guard let controller = window.controller else { return nil }
            return ScriptableBrowserTab(tabID: controller.pane.activeTabID, window: controller)
        case let id as String:
            return BrowserScripting.tab(uniqueID: id)
        default:
            return nil
        }
    }

    /// The tab a `responds-to` handler is running its command for, while it
    /// runs: `.some(nil)` when the receiver names no open tab.
    private static var receiver: ScriptableBrowserTab??

    /// Whether a handler is running a command for its receiver now.
    static var isRunningForReceiver: Bool { receiver != nil }

    /// Runs `command` for one receiver, a tab or a window (its front tab).
    /// Cocoa refuses a command sent to an object whose class does not list it
    /// with -1708, and calls the handler once per receiver, so a command sent
    /// to `every browser tab` acts on each in turn.
    static func perform(_ command: NSScriptCommand, for tab: ScriptableBrowserTab?) -> Any? {
        let previous = receiver
        receiver = .some(tab)
        defer { receiver = previous }
        return command.performDefaultImplementation()
    }

    /// The direct parameter's tab: the receiver a handler runs the command
    /// for, what the command was sent to when the script named a tab as its
    /// receiver, else the direct parameter.
    static func directTab(of command: NSScriptCommand) -> ScriptableBrowserTab? {
        if let receiver { return receiver?.isOpen == true ? receiver : nil }
        if let receivers = command.evaluatedReceivers {
            if let tab = receivers as? ScriptableBrowserTab { return tab.isOpen ? tab : nil }
            if let tabs = receivers as? [ScriptableBrowserTab], tabs.count == 1 {
                return tabs[0].isOpen ? tabs[0] : nil
            }
        }
        return tab(command.directParameter)
    }

    static func fail(_ command: NSScriptCommand, _ message: String, number: Int = Int(errAENoSuchObject)) {
        command.scriptErrorNumber = number
        command.scriptErrorString = message
    }

    static let noTab = "No such browser tab: name an open one, or open a browser window first."
    static let oneTab = "A page command waits for its page, so it takes one browser tab: name one at a time."

    /// Whether the command was sent to more than one receiver (`every browser tab`).
    static func hasSeveralReceivers(_ command: NSScriptCommand) -> Bool {
        ((command.evaluatedReceivers as? [Any])?.count ?? 0) > 1
    }
}

/// What the four history commands share: they act on one tab's engine and
/// answer at once, never waiting for the page.
class BrowserTabEngineCommand: MainActorScriptCommandBase {
    @MainActor
    func act(on engine: any BrowserEngine) {}

    @MainActor
    override func performMain() -> Any? {
        guard requireFeature(WebBrowserWindowsFeature.self, unavailable: BrowserCommandTarget.unavailable) != nil
        else { return nil }
        guard let tab = BrowserCommandTarget.directTab(of: self),
              let engine = tab.pane?.engine(forTab: tab.tabID) else {
            BrowserCommandTarget.fail(self, BrowserCommandTarget.noTab)
            return nil
        }
        act(on: engine)
        return nil
    }
}

/// `go back`: the tab's previous page. Nothing when there is none.
@objc(BrowserGoBackCommand)
final class BrowserGoBackCommand: BrowserTabEngineCommand {
    @MainActor override func act(on engine: any BrowserEngine) { if engine.canGoBack { engine.goBack() } }
}

/// `go forward`: the tab's next page. Nothing when there is none.
@objc(BrowserGoForwardCommand)
final class BrowserGoForwardCommand: BrowserTabEngineCommand {
    @MainActor override func act(on engine: any BrowserEngine) { if engine.canGoForward { engine.goForward() } }
}

/// `reload`: loads the tab's page again.
@objc(BrowserReloadCommand)
final class BrowserReloadCommand: BrowserTabEngineCommand {
    @MainActor override func act(on engine: any BrowserEngine) { engine.reload() }
}

/// `stop loading`: stops the tab's page loading.
@objc(BrowserStopLoadingCommand)
final class BrowserStopLoadingCommand: BrowserTabEngineCommand {
    @MainActor override func act(on engine: any BrowserEngine) { engine.stopLoading() }
}

/// `clear history`: removes every visit, as Clear History does.
@objc(BrowserClearHistoryCommand)
final class BrowserClearHistoryCommand: MainActorScriptCommandBase {
    @MainActor
    override func performMain() -> Any? {
        guard requireFeature(WebBrowserWindowsFeature.self, unavailable: BrowserCommandTarget.unavailable) != nil
        else { return nil }
        do {
            try BrowserScripting.clearHistory()
        } catch let error as ScriptingError {
            error.report(to: self)
        } catch {
            BrowserCommandTarget.fail(self, error.localizedDescription, number: errOSACantAssign)
        }
        return nil
    }
}

// MARK: - Page commands

/// The page commands, which drive the page through the browser tools
/// (`BrowserToolSet`, BrowserAutomation) exactly as an agent's calls do, so
/// the same switches hold: Settings' browser automation, JavaScript
/// evaluation, the pane's agent access and its local-file refusal. A command
/// selects its tab first (a tool acts on the window's front tab), waits for
/// the tool and answers its text; a tool's refusal is the script's error.
class BrowserPageCommand: MainActorScriptCommandBase {

    /// The tool calls the command makes, in order; the last one's text is
    /// the answer. Thrown text is the script's error.
    @MainActor
    func run(in tab: ScriptableBrowserTab, tools: BrowserPageTools) async throws -> Any? { nil }

    /// Where the tab is named: the direct parameter, unless a subclass's
    /// direct parameter is its text and the tab is a named parameter.
    @MainActor
    func tabReference() -> ScriptableBrowserTab? { BrowserCommandTarget.directTab(of: self) }

    @MainActor
    override func performMain() -> Any? {
        guard requireFeature(WebBrowserWindowsFeature.self, unavailable: BrowserCommandTarget.unavailable) != nil
        else { return nil }
        // Cocoa runs a responds-to handler once per receiver, and one command
        // suspends and resumes only once, so a page command takes one tab.
        guard !BrowserCommandTarget.hasSeveralReceivers(self) else {
            BrowserCommandTarget.fail(self, BrowserCommandTarget.oneTab, number: errOSACantAssign)
            return nil
        }
        guard let tab = tabReference(), let window = tab.window else {
            BrowserCommandTarget.fail(self, BrowserCommandTarget.noTab)
            return nil
        }
        // The tools act on a window's front tab; a background tab comes to
        // the front of its own window, which stays where it is.
        window.pane.activateTab(id: tab.tabID)
        let tools = BrowserPageTools(paneID: window.browserWindowID)
        suspendExecution()
        Task { @MainActor in
            do {
                let result = try await self.run(in: tab, tools: tools)
                self.resumeExecution(withResult: result)
            } catch {
                BrowserCommandTarget.fail(self, "\(error)", number: errOSACantAssign)
                self.resumeExecution(withResult: nil)
            }
        }
        return nil
    }
}

/// `navigate <tab> to <address>`: loads the address and answers once the
/// page has loaded, with the tool's report (its title and address).
@objc(BrowserNavigateCommand)
final class BrowserNavigateCommand: BrowserPageCommand {
    @MainActor override func run(in tab: ScriptableBrowserTab, tools: BrowserPageTools) async throws -> Any? {
        let text = ScriptDescriptorValue.decode(evaluatedArguments?["URL"]) as? String ?? ""
        let url = try BrowserScripting.validURL(text, className: BrowserScripting.Class.tab, operation: "navigated")
        return try await tools.call("browser_navigate", ["url": url.absoluteString])
    }
}

/// `click element <text> in <tab>`: clicks the element whose name or text
/// matches, as `browser_find` finds it.
@objc(BrowserClickElementCommand)
final class BrowserClickElementCommand: BrowserPageCommand {
    @MainActor override func tabReference() -> ScriptableBrowserTab? {
        BrowserCommandTarget.tab(evaluatedArguments?["Tab"])
    }

    @MainActor override func run(in tab: ScriptableBrowserTab, tools: BrowserPageTools) async throws -> Any? {
        let text = ScriptDescriptorValue.decode(directParameter) as? String ?? ""
        let target = try await tools.element(matching: text)
        return try await tools.call("browser_click", ["ref": target.ref, "generation": target.generation])
    }
}

/// `type text <text> into <tab> [matching <element>] [submitting <bool>]`:
/// types into the element whose name or text matches `matching`, then
/// presses Return when `submitting` is true.
@objc(BrowserTypeTextCommand)
final class BrowserTypeTextCommand: BrowserPageCommand {
    @MainActor override func tabReference() -> ScriptableBrowserTab? {
        BrowserCommandTarget.tab(evaluatedArguments?["Tab"])
    }

    @MainActor override func run(in tab: ScriptableBrowserTab, tools: BrowserPageTools) async throws -> Any? {
        let text = ScriptDescriptorValue.decode(directParameter) as? String ?? ""
        let field = ScriptDescriptorValue.decode(evaluatedArguments?["Element"]) as? String ?? ""
        let submit = ScriptDescriptorValue.decode(evaluatedArguments?["Submit"]) as? Bool ?? false
        let target = try await tools.element(matching: field)
        return try await tools.call("browser_type", [
            "ref": target.ref, "generation": target.generation, "text": text, "submit": submit
        ])
    }
}

/// `evaluate JavaScript <expression> in <tab>`: the expression's value, as
/// text. Refused unless Settings allows JavaScript evaluation.
@objc(BrowserEvaluateJavaScriptCommand)
final class BrowserEvaluateJavaScriptCommand: BrowserPageCommand {
    @MainActor override func tabReference() -> ScriptableBrowserTab? {
        BrowserCommandTarget.tab(evaluatedArguments?["Tab"])
    }

    @MainActor override func run(in tab: ScriptableBrowserTab, tools: BrowserPageTools) async throws -> Any? {
        let expression = ScriptDescriptorValue.decode(directParameter) as? String ?? ""
        return try await tools.call("browser_evaluate", ["expression": expression])
    }
}

/// The browser tools, called on one window's pane.
@MainActor
struct BrowserPageTools {

    struct Failure: Error, CustomStringConvertible {
        let description: String
    }

    let paneID: String
    let toolSet: BrowserToolSet

    init(paneID: String, toolSet: BrowserToolSet = BrowserToolSet(directory: StandaloneBrowserPaneDirectory())) {
        self.paneID = paneID
        self.toolSet = toolSet
    }

    /// The tool's text, or its refusal thrown.
    func call(_ name: String, _ arguments: [String: Any]) async throws -> String {
        var arguments = arguments
        arguments["pane_id"] = paneID
        let json = try JSONSerialization.data(withJSONObject: arguments)
        let (content, isError) = await toolSet.callTool(name: name, argumentsJSON: json, caller: nil)
        if isError { throw Failure(description: content) }
        return content
    }

    /// The first element `browser_find` matches to `text`, with the snapshot
    /// generation its ref belongs to.
    func element(matching text: String) async throws -> (ref: String, generation: Int) {
        guard !text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else {
            throw Failure(description: "name the element: its label or its text.")
        }
        let snapshot = try await call("browser_snapshot", [:])
        let found = try await call("browser_find", ["text": text])
        guard let ref = Self.firstRef(in: found) else {
            throw Failure(description: "no element on the page matches “\(text)”.")
        }
        // A ref is only good for the snapshot it came from, so a made-up
        // generation would send the action against the wrong page state.
        guard let generation = Self.generation(in: snapshot) else {
            throw Failure(description: "the page's snapshot named no generation, so “\(text)” cannot be acted on.")
        }
        return (ref, generation)
    }

    /// The first `eN` ref of a `browser_find` answer.
    static func firstRef(in text: String) -> String? {
        for line in text.split(separator: "\n") {
            let word = line.trimmingCharacters(in: .whitespaces).split(separator: " ").first.map(String.init) ?? ""
            if word.count > 1, word.first == "e", Int(word.dropFirst()) != nil { return word }
        }
        return nil
    }

    /// The `generation: N` of a `browser_snapshot` answer.
    static func generation(in text: String) -> Int? {
        for line in text.split(separator: "\n") {
            let trimmed = line.trimmingCharacters(in: .whitespaces)
            guard trimmed.lowercased().hasPrefix("generation:") else { continue }
            return Int(trimmed.dropFirst("generation:".count).trimmingCharacters(in: .whitespaces))
        }
        return nil
    }
}

// MARK: - Receivers

extension ScriptableBrowserTab {
    /// `go back browser tab 2 of browser window 1` and the other tab
    /// commands sent to a tab (the sdef's `responds-to`).
    @objc func handleScriptCommand(_ command: NSScriptCommand) -> Any? {
        BrowserCommandTarget.perform(command, for: self)
    }
}

extension ScriptableBrowserWindow {
    /// A tab command sent to a window acts on its front tab.
    @objc func handleScriptCommand(_ command: NSScriptCommand) -> Any? {
        let tab = controller.map { ScriptableBrowserTab(tabID: $0.pane.activeTabID, window: $0) }
        return BrowserCommandTarget.perform(command, for: tab)
    }
}
