import Testing
import AppKit
import Foundation
@testable import AgenticDeveloperHubSDKMacOS

/// Script commands whose feature the host has not registered, hand-built as
/// `MainActorScriptCommandTests` builds its fixtures: Cocoa Scripting is not
/// running here, and nothing dispatches these by AppleEvent, so the
/// four-char codes are arbitrary.
///
/// The test process's application delegate is not a `ScriptingHost`, so no
/// feature is registered: each command must answer with a script error,
/// never a quiet success that did nothing.
@Suite("Script commands of an unregistered feature")
@MainActor
struct MissingFeatureScriptCommandsTests {

    private func makeDescription() -> NSScriptCommandDescription {
        NSScriptCommandDescription(
            suiteName: "AgenticTestSuite",
            commandName: "feature",
            dictionary: [
                "CommandClass": "NSScriptCommand",
                "AppleEventCode": "ftrC",
                "AppleEventClassCode": "tstS"
            ]
        )!
    }

    /// Every command that reaches its feature through `requireFeature`, with
    /// the error it must report. `send chat message` takes text first.
    private func cases() -> [(name: String, command: MainActorScriptCommandBase, error: String)] {
        let description = makeDescription()
        let send = SendChatMessageCommand(commandDescription: description)
        send.directParameter = "hello"
        let browse = OpenFileBrowserCommand(commandDescription: description)
        browse.directParameter = "/tmp"
        return [
            ("new terminal", NewTerminalCommand(commandDescription: description),
             "Terminal sessions are not available."),
            ("new terminal session", NewTerminalSessionCommand(commandDescription: description),
             "Terminal sessions are not available."),
            ("toggle terminal sidebar", ToggleTerminalSidebarCommand(commandDescription: description),
             "Terminal sessions are not available."),
            ("show ai chat", ShowAIChatCommand(commandDescription: description), "AI Chat is not available."),
            ("hide ai chat", HideAIChatCommand(commandDescription: description), "AI Chat is not available."),
            ("send chat message", send, "AI Chat is not available."),
            ("get chat messages", GetChatMessagesCommand(commandDescription: description), "AI Chat is not available."),
            ("clear chat", ClearChatCommand(commandDescription: description), "AI Chat is not available."),
            ("show notes", ShowNotesCommand(commandDescription: description), "Notes are not available."),
            ("hide notes", HideNotesCommand(commandDescription: description), "Notes are not available."),
            ("show quick note", ShowQuickNoteCommand(commandDescription: description), "Notes are not available."),
            ("open file browser", browse, "File Browser windows are not available.")
        ]
    }

    @Test("each command reports its feature as unavailable and returns nil")
    func reportsMissingFeature() throws {
        _ = NSApplication.shared
        // Stop before running anything if a host is registered: under a host
        // app these commands would open real windows and sessions.
        try #require(NSApp.scriptingHost == nil, "the fixture assumes no scripting host")
        for (name, command, error) in cases() {
            #expect(command.performDefaultImplementation() == nil, "\(name)")
            #expect(command.scriptErrorNumber == errOSACantAssign, "\(name)")
            #expect(command.scriptErrorString == error, "\(name)")
        }
    }

    @Test("the terminal commands are registered under the class names the sdef names")
    func terminalObjcNamesMatchTheSdef() {
        #expect(NSClassFromString("NewTerminalCommand") === NewTerminalCommand.self)
        #expect(NSClassFromString("NewTerminalSessionCommand") === NewTerminalSessionCommand.self)
        #expect(NSClassFromString("ToggleTerminalSidebarCommand") === ToggleTerminalSidebarCommand.self)
    }
}
