import Testing
import AppKit
import Foundation
@testable import AgenticDeveloperHubSDKMacOS

/// A script's `quit` terminates at once, and ends a running modal session
/// first, because AppKit answers a quit during `runModal` with "User
/// canceled" (-128) and keeps running.
@Suite("Script quit")
@MainActor
struct ScriptQuitCommandTests {

    @Test("with no modal session, quit terminates at once")
    func noModalTerminates() {
        #expect(ScriptQuit.step(modalSessionRunning: false) == .terminate)
    }

    @Test("during a modal session, quit stops it before terminating")
    func modalStopsFirst() {
        #expect(ScriptQuit.step(modalSessionRunning: true) == .stopModalThenTerminate)
    }

    @Test("a modal that survives its stops is left to terminate, never re-queued for ever")
    func modalThatSurvivesTerminates() {
        #expect(ScriptQuit.step(modalSessionRunning: true, stopsSoFar: ScriptQuit.modalStopLimit - 1)
            == .stopModalThenTerminate)
        #expect(ScriptQuit.step(modalSessionRunning: true, stopsSoFar: ScriptQuit.modalStopLimit) == .terminate)
    }

    @Test("the sdef's class name resolves to the quit command")
    func classNameResolves() {
        let cls: AnyClass? = NSClassFromString("ScriptQuitCommand")
        #expect(cls === ScriptQuitCommand.self)
        #expect(cls?.isSubclass(of: NSQuitCommand.self) == true)
    }
}
