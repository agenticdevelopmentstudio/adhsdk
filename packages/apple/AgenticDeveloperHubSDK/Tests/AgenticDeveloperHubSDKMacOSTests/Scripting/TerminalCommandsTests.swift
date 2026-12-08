import Testing
import AppKit
import Foundation
@testable import AgenticDeveloperHubSDKMacOS

/// The terminal script commands, hand-built as `MainActorScriptCommandTests`
/// builds its fixtures: Cocoa Scripting is not running here, and nothing
/// dispatches these by AppleEvent, so the four-char codes are arbitrary.
///
/// The test process's application delegate is not a `ScriptingHost`, so no
/// `TerminalCoordinator` is registered: each command must answer that with a
/// script error, never a quiet success that opened nothing.
@Suite("Terminal script commands")
@MainActor
struct TerminalCommandsTests {

    private func makeDescription() -> NSScriptCommandDescription {
        NSScriptCommandDescription(
            suiteName: "AgenticTestSuite",
            commandName: "terminal",
            dictionary: [
                "CommandClass": "NSScriptCommand",
                "AppleEventCode": "trmC",
                "AppleEventClassCode": "tstS"
            ]
        )!
    }

    private func commands() -> [(String, MainActorScriptCommand)] {
        let description = makeDescription()
        return [
            ("new terminal", NewTerminalCommand(commandDescription: description)),
            ("new terminal session", NewTerminalSessionCommand(commandDescription: description)),
            ("toggle terminal sidebar", ToggleTerminalSidebarCommand(commandDescription: description))
        ]
    }

    @Test("with no terminal feature, each command reports an error and returns nil")
    func reportsMissingFeature() {
        _ = NSApplication.shared
        #expect(NSApp.scriptingHost == nil, "the fixture assumes no scripting host")
        for (name, command) in commands() {
            #expect(command.performDefaultImplementation() == nil, "\(name)")
            #expect(command.scriptErrorNumber == errOSACantAssign, "\(name)")
            #expect(command.scriptErrorString == "Terminal sessions are not available.", "\(name)")
        }
    }

    @Test("each command is registered under the class name the sdef names")
    func objcNamesMatchTheSdef() {
        #expect(NSClassFromString("NewTerminalCommand") === NewTerminalCommand.self)
        #expect(NSClassFromString("NewTerminalSessionCommand") === NewTerminalSessionCommand.self)
        #expect(NSClassFromString("ToggleTerminalSidebarCommand") === ToggleTerminalSidebarCommand.self)
    }
}
