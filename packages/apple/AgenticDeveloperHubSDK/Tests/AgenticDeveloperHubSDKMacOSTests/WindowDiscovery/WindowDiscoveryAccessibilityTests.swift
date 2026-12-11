import Testing
import Foundation
import CoreGraphics
import AppKit
@testable import AgenticDeveloperHubSDKCoreMacOS
@testable import AgenticDeveloperHubSDKMacOS

/// What VoiceOver reads for Window Discovery's custom controls, and which keys
/// press them: the section header (a disclosure triangle) and a window row (a
/// button) are `ClickableView`s, which take focus and answer Space and Return.
@MainActor
@Suite("WindowDiscovery accessibility", .serialized)
struct WindowDiscoveryAccessibilityTests {

    private func window(_ title: String, match: Bool = false) -> DiscoveredWindow {
        DiscoveredWindow(id: 7, title: title, pid: 1, isMatch: match)
    }

    @Test("wdisc-ax-001: a header reads the app and its window count")
    func headerLabel() {
        let one = DiscoveredApp(id: 1, name: "Safari", icon: nil, windows: [window("A")])
        let two = DiscoveredApp(id: 1, name: "Xcode", icon: nil, windows: [window("A"), window("B")])
        #expect(DiscoveredAppSectionView.headerLabel(for: one) == "Safari, 1 window")
        #expect(DiscoveredAppSectionView.headerLabel(for: two) == "Xcode, 2 windows")
    }

    @Test("wdisc-ax-002: a row reads its title, a stand-in when it has none, and a match")
    func rowLabel() {
        #expect(DiscoveredWindowRowView.label(for: window("README.md")) == "README.md")
        #expect(DiscoveredWindowRowView.label(for: window("")) == "Untitled window")
        #expect(DiscoveredWindowRowView.label(for: window("MyApp", match: true)) == "MyApp, match")
    }

    @Test("wdisc-ax-003: Space, Return and Enter press; other keys do not")
    func pressKeys() {
        for key in [" ", "\r", "\u{3}"] {
            #expect(ClickableView.isPressKey(key))
        }
        for key in ["a", "\t", "", nil] as [String?] {
            #expect(!ClickableView.isPressKey(key))
        }
    }

    @Test("wdisc-ax-004: Tab stops at a header or row only with full keyboard access on")
    func tabStopFollowsFullKeyboardAccess() {
        let old = FullKeyboardAccess.override
        defer { FullKeyboardAccess.override = old }
        let window = NSWindow(contentRect: NSRect(x: 0, y: 0, width: 300, height: 60),
                              styleMask: [.titled], backing: .buffered, defer: false)
        window.isReleasedWhenClosed = false
        let view = ClickableView(role: .disclosureTriangle) {}
        view.frame = NSRect(x: 10, y: 10, width: 200, height: 24)
        window.contentView?.addSubview(view)
        defer { withExtendedLifetime(window) {} }
        FullKeyboardAccess.override = false
        #expect(!view.canBecomeKeyView)
        // A click or an AX focus request still focuses it.
        #expect(view.acceptsFirstResponder)
        FullKeyboardAccess.override = true
        #expect(view.canBecomeKeyView)
    }
}
