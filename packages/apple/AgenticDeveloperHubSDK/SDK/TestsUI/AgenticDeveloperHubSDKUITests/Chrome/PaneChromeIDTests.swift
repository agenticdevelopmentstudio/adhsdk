import Testing
import AppKit
import AgenticDeveloperHubSDK
@testable import AgenticDeveloperHubSDKUI

/// Pane chrome identifiers are `pane.<pane>.<part>`, so a window of several
/// panes carries each once, and the part stays the suffix a caller that does
/// not know the pane matches on.
@MainActor
@Suite("PaneChromeID")
struct PaneChromeIDTests {

    @Test("a pane id goes between pane. and the part")
    func scopedShape() {
        #expect(PaneChromeID.identifier(.close, pane: "partner") == "pane.partner.close")
        #expect(PaneChromeID.identifier(.minimizedGlyph, pane: "A-1") == "pane.A-1.minimized.glyph")
    }

    @Test("no pane id keeps the bare identifier")
    func bareShape() {
        #expect(PaneChromeID.identifier(.title, pane: nil) == "pane.title")
        #expect(PaneChromeID.identifier(.title, pane: "") == "pane.title")
        #expect(PaneChromeID.identifier(.title, pane: "...") == "pane.title")
    }

    @Test("dots and spaces in a pane id never make an extra component")
    func sanitizes() {
        #expect(PaneChromeID.identifier(.zoom, pane: "a.b c") == "pane.a-b-c.zoom")
    }

    @Test("two panes give two different identifiers for every part")
    func uniquePerPane() {
        for part in PaneChromeID.Part.allCases {
            #expect(PaneChromeID.identifier(part, pane: UUID().uuidString)
                    != PaneChromeID.identifier(part, pane: UUID().uuidString))
        }
    }

    @Test("a part is found by suffix whatever the pane, and only that part")
    func matchesBySuffix() {
        let id = UUID().uuidString
        #expect(PaneChromeID.matches("pane.\(id).close", part: .close))
        #expect(PaneChromeID.matches("pane.close", part: .close))
        #expect(!PaneChromeID.matches("pane.\(id).close", part: .zoom))
        // The minimize picker's arrows are not the minimize button.
        #expect(!PaneChromeID.matches("pane.minimize.top", part: .minimize))
        #expect(!PaneChromeID.matches("pane.options.settings", part: .options))
        #expect(!PaneChromeID.matches("git.title", part: .title))
        #expect(PaneChromeID.pane(of: "pane.\(id).close", part: .close) == id)
        #expect(PaneChromeID.pane(of: "pane.close", part: .close) == nil)
    }

    @Test("a scoped cluster qualifies every button, restore and zoom included")
    func clusterIsScoped() {
        let cluster = PaneControlCluster()
        cluster.chromeID = "p1"
        #expect(cluster.closeButton.accessibilityIdentifier() == "pane.p1.close")
        #expect(cluster.minimizeButton.accessibilityIdentifier() == "pane.p1.minimize")
        #expect(cluster.zoomButton.accessibilityIdentifier() == "pane.p1.zoom")
        #expect(cluster.moveButton.accessibilityIdentifier() == "pane.p1.move")
        #expect(cluster.fitButton.accessibilityIdentifier() == "pane.p1.fit")
        cluster.isMinimized = true
        #expect(cluster.minimizeButton.accessibilityIdentifier() == "pane.p1.restore")
        cluster.isMinimized = false
        #expect(cluster.minimizeButton.accessibilityIdentifier() == "pane.p1.minimize")
    }

    @Test("a scoped title bar qualifies its title, icon and controls")
    func titleBarIsScoped() {
        let bar = PaneTitleBarView()
        bar.chromeID = "p2"
        #expect(bar.titleLabel.accessibilityIdentifier() == "pane.p2.title")
        #expect(bar.iconView.accessibilityIdentifier() == "pane.p2.icon")
        #expect(bar.controls.closeButton.accessibilityIdentifier() == "pane.p2.close")
        bar.chromeID = nil
        #expect(bar.titleLabel.accessibilityIdentifier() == "pane.title")
        #expect(bar.controls.closeButton.accessibilityIdentifier() == "pane.close")
    }

    @Test("a scoped minimized strip qualifies its restore button and glyph")
    func stripIsScoped() {
        let strip = PaneMinimizedStripView(edge: .leading)
        strip.chromeID = "p3"
        #expect(strip.restoreButton.accessibilityIdentifier() == "pane.p3.restore")
        #expect(strip.glyphView.accessibilityIdentifier() == "pane.p3.minimized.glyph")
    }
}
