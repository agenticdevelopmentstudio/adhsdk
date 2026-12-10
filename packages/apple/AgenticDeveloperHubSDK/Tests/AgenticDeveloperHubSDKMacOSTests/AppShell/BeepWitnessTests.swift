import AppKit
@testable import AgenticDeveloperHubSDKMacOS
import Testing

/// The witness's gate and the line a check reads. Nothing here plays a sound:
/// the callback itself is AudioToolbox's.
@MainActor
struct BeepWitnessTests {

    @Test("Outside a test home the witness is not installed")
    func notInstalledWithoutTestHome() {
        #expect(BeepWitness.installIfNeeded(environment: [:]) == false)
        #expect(BeepWitness.installIfNeeded(environment: ["APP_TEST_HOME": ""]) == false)
    }

    @Test("A refusal's line names its call site and is not a beep line")
    func refusalLine() {
        let line = BeepWitness.refusalLine(site: "Module/File.swift:12")
        #expect(line.hasPrefix(BeepWitness.refusalPrefix))
        #expect(!line.hasPrefix(BeepWitness.prefix))
        #expect(line.contains("Module/File.swift:12"))
    }

    @Test("refuse() tells the observer its own call site, then announces")
    func refuseReportsItsSite() {
        var sites: [String] = []
        var announced = 0
        let previousObserver = RefusalFeedback.observer
        let previousAnnounce = RefusalFeedback.announce
        defer {
            RefusalFeedback.observer = previousObserver
            RefusalFeedback.announce = previousAnnounce
        }
        RefusalFeedback.observer = { sites.append($0) }
        RefusalFeedback.announce = { announced += 1 }
        RefusalFeedback.refuse(); let line = #line
        #expect(announced == 1)
        #expect(sites == ["AgenticDeveloperHubSDKMacOSTests/BeepWitnessTests.swift:\(line)"])
    }

    @Test("A line with nothing to report still names the beep")
    func lineWithoutContext() {
        let line = BeepWitness.line(event: nil, keyWindow: nil, firstResponder: nil)
        #expect(line.hasPrefix(BeepWitness.prefix))
        #expect(line.contains("event none"))
        #expect(line.contains("key window none"))
    }

    @Test("A key event is described by its key code and characters")
    func lineWithKeyEvent() throws {
        let event = try #require(NSEvent.keyEvent(
            with: .keyDown, location: .zero, modifierFlags: [], timestamp: 0,
            windowNumber: 0, context: nil, characters: "\u{1b}",
            charactersIgnoringModifiers: "\u{1b}", isARepeat: false, keyCode: 53))
        let window = NSWindow(contentRect: .zero, styleMask: [], backing: .buffered, defer: true)
        window.identifier = NSUserInterfaceItemIdentifier("probe.window")
        let line = BeepWitness.line(event: event, keyWindow: window, firstResponder: window)
        #expect(line.contains("event keyDown keyCode 53"))
        #expect(line.contains("key window probe.window"))
        #expect(line.contains("first responder NSWindow"))
    }
}
