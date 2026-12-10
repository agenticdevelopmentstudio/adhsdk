import Testing
import AppKit
@testable import AgenticDeveloperHubSDKUI

/// The helper every view in this framework tags itself with. It answers here,
/// from the chrome tier, so a chrome view does not have to reach up into a
/// framework above it to be addressable by a UI test.
@MainActor
@Suite("AccessibilityID")
struct AccessibilityIDTests {

    @Test("tagging a view sets the identifier AppKit exposes")
    func viewIsTagged() {
        let view = NSView()
        view.accessibilityID("pane.close")
        #expect(view.accessibilityIdentifier() == "pane.close")
    }

    /// The return value is what makes `let label = ThemedLabel(…).accessibilityID(…)`
    /// read as one statement, and it has to be `Self` rather than `NSView` or
    /// the assignment loses the concrete type.
    @Test("tagging returns the same object, at its own type")
    func taggingIsChainable() {
        let button = NSButton()
        let returned: NSButton = button.accessibilityID("pane.zoom")
        #expect(returned === button)
    }

    @Test("menu items and windows tag the same way")
    func menuItemsAndWindowsAreTaggable() {
        let item = NSMenuItem()
        item.accessibilityID("whippet.menu.file.open-project")
        #expect(item.accessibilityIdentifier() == "whippet.menu.file.open-project")

        let window = NSWindow()
        window.accessibilityID("project-chooser.window")
        #expect(window.accessibilityIdentifier() == "project-chooser.window")
    }

    @Test("a label a caller set on the stepper or its cell wins on both")
    func stepperKeepsCallerLabel() {
        let onStepper = NSStepper()
        onStepper.setAccessibilityLabel("Custom")
        onStepper.accessibilityID("padding.top", arrowsFor: "top padding")
        #expect(onStepper.accessibilityLabel() == "Custom")
        #expect(onStepper.cell?.accessibilityLabel() == "Custom")

        let onCell = NSStepper()
        onCell.cell?.setAccessibilityLabel("Font size")
        onCell.accessibilityID("typography.code", arrowsFor: "code size")
        #expect(onCell.accessibilityLabel() == "Font size")
        #expect(onCell.cell?.accessibilityLabel() == "Font size")

        // A caller's label also survives a second call.
        onStepper.accessibilityID("padding.left", arrowsFor: "left padding")
        #expect(onStepper.cell?.accessibilityLabel() == "Custom")
    }

    @Test("a second call relabels a stepper the helper labelled")
    func stepperRelabels() {
        let stepper = NSStepper().accessibilityID("padding.top", arrowsFor: "top padding")
        stepper.accessibilityID("padding.bottom", arrowsFor: "bottom padding")
        #expect(stepper.accessibilityLabel() == "Bottom padding")
        #expect(stepper.cell?.accessibilityLabel() == "Bottom padding")
    }

    @Test("a mixed-case first word is left as written")
    func stepperLabelKeepsMixedCase() {
        #expect(NSStepper.displayLabel("iOS simulator scale") == "iOS simulator scale")
        #expect(NSStepper.displayLabel("top padding") == "Top padding")
    }

    @Test("a stepper's identifier reaches its cell and both arrows, which get labels")
    func stepperArrowsAreTagged() {
        let stepper = NSStepper().accessibilityID("padding.top", arrowsFor: "top padding")
        #expect(stepper.accessibilityIdentifier() == "padding.top")
        #expect(stepper.cell?.accessibilityIdentifier() == "padding.top")
        // The stepper is icon-only, so it and its cell (the AXIncrementor)
        // carry the subject as their label.
        #expect(stepper.accessibilityLabel() == "Top padding")
        #expect(stepper.cell?.accessibilityLabel() == "Top padding")
        let arrows = (stepper.cell?.accessibilityChildren() ?? []).compactMap { $0 as? NSAccessibilityProtocol }
        #expect(Set(arrows.map { $0.accessibilityIdentifier() })
                == ["padding.top.increment", "padding.top.decrement"])
        #expect(Set(arrows.compactMap { $0.accessibilityLabel() })
                == ["Increase top padding", "Decrease top padding"])
        // AppKit's own arrows kept an identifier in process but never served
        // it, so the arrows must be the toolkit's, on both protocols.
        #expect(arrows.allSatisfy { $0 is AccessibilityStepperArrow })
        let legacy = stepper.cell?.accessibilityAttributeValue(.children) as? [Any] ?? []
        #expect(legacy.count == 2 && legacy.allSatisfy { $0 is AccessibilityStepperArrow })
        #expect(arrows.map { $0.accessibilitySubrole() } == [.incrementArrow, .decrementArrow])
    }

    @MainActor
    final class StepperTarget: NSObject {
        var values: [Double] = []
        @objc func changed(_ sender: NSStepper) { values.append(sender.doubleValue) }
    }

    @Test("tagging a configured stepper keeps its configuration, and pressing an arrow steps it")
    func stepperArrowPressSteps() {
        let target = StepperTarget()
        let stepper = NSStepper()
        stepper.minValue = 0
        stepper.maxValue = 3
        stepper.increment = 1
        // NSStepper wraps by default; this one clamps, so the swap must keep it.
        stepper.valueWraps = false
        stepper.doubleValue = 2
        stepper.tag = 7
        stepper.target = target
        stepper.action = #selector(StepperTarget.changed(_:))
        stepper.accessibilityID("padding.top", arrowsFor: "top padding")
        #expect(stepper.cell is AccessibilityIdentifiedStepperCell)
        #expect(stepper.minValue == 0 && stepper.maxValue == 3 && stepper.increment == 1)
        #expect(!stepper.valueWraps)
        #expect(stepper.doubleValue == 2 && stepper.tag == 7)
        let arrows = (stepper.cell as? AccessibilityIdentifiedStepperCell)?.arrows ?? []
        #expect(arrows.count == 2)
        guard arrows.count == 2 else { return }
        #expect(arrows[0].accessibilityPerformPress())
        #expect(arrows[0].accessibilityPerformPress())  // clamps at the maximum
        #expect(arrows[1].accessibilityPerformPress())
        #expect(target.values == [3, 3, 2])
        // A wrapping stepper goes round past either end, as AppKit's arrows do.
        stepper.valueWraps = true
        stepper.doubleValue = 3
        #expect(arrows[0].accessibilityPerformPress())
        #expect(arrows[1].accessibilityPerformPress())
        #expect(target.values == [3, 3, 2, 0, 3])
        stepper.isEnabled = false
        #expect(!arrows[0].accessibilityPerformPress())
    }

    @Test("an identified tab item answers AXIdentifier and keeps its other attributes")
    func tabItemAnswersItsIdentifier() {
        let item = AccessibilityIdentifiedTabViewItem(identifier: "edit", accessibilityID: "theme.tab.edit")
        item.label = "Edit"
        item.view = NSView()
        let tabs = NSTabView()
        tabs.addTabViewItem(item)
        #expect(item.identifier as? String == "edit")
        #expect(item.accessibilityAttributeNames().contains(.identifier))
        #expect(item.accessibilityAttributeValue(.identifier) as? String == "theme.tab.edit")
        #expect(item.accessibilityAttributeValue(.title) as? String == "Edit")
    }

    @Test("slug splits on whitespace, punctuation and camelCase")
    func slugSplitsOnEveryBoundary() {
        #expect(AccessibilityID.slug("aiChat") == "ai-chat")
        #expect(AccessibilityID.slug("Session Window") == "session-window")
        #expect(AccessibilityID.slug("Quick Note!") == "quick-note")
    }

    @Test("a back/forward control's segments take its identifier and are labelled")
    func backForwardSegmentsAreTagged() {
        let control = BackForwardControl()
        control.accessibilityID("settings.navigation")
        let segments = control.segmentElements
        #expect(segments.map { $0.accessibilityIdentifier() } == ["settings.navigation.back", "settings.navigation.forward"])
        #expect(segments.map { $0.accessibilityLabel() } == ["Back", "Forward"])
        #expect((control.accessibilityChildren() ?? []).count == 2)

        let history = BackForwardControl(showsHistoryMenu: true)
        history.accessibilityID("editor.navigation")
        #expect(history.segmentElements.map { $0.accessibilityIdentifier() }
                == ["editor.navigation.back", "editor.navigation.history", "editor.navigation.forward"])
    }

    @Test("a segment's press steps only when the segment is enabled")
    func backForwardSegmentPress() {
        let control = BackForwardControl()
        var steps: [String] = []
        control.onBack = { steps.append("back") }
        control.onForward = { steps.append("forward") }
        #expect(control.segmentElements[0].accessibilityPerformPress() == false)
        control.canGoBack = true
        control.canGoForward = true
        _ = control.segmentElements[1].accessibilityPerformPress()
        _ = control.segmentElements[0].accessibilityPerformPress()
        #expect(steps == ["forward", "back"])
    }

    @Test("a themed search field's search and clear buttons take its identifier")
    func searchFieldButtonsAreTagged() {
        let field = ThemedSearchField(placeholder: "Search")
        field.accessibilityID("settings.search")
        let cell = field.cell as? NSSearchFieldCell
        #expect(cell?.searchButtonCell?.accessibilityIdentifier() == "settings.search.search")
        #expect(cell?.cancelButtonCell?.accessibilityIdentifier() == "settings.search.clear")
        #expect(cell?.cancelButtonCell?.accessibilityLabel() == "Clear")

        field.setAccessibilityIdentifier(nil)
        #expect(cell?.searchButtonCell?.accessibilityIdentifier() ?? "" == "")
        #expect(cell?.cancelButtonCell?.accessibilityIdentifier() ?? "" == "")
    }

    @Test("a search field never laid out publishes its search button under the button's identifier")
    func unlaidSearchFieldPublishesButtonIdentifier() throws {
        let window = NSWindow(
            contentRect: NSRect(x: 0, y: 0, width: 300, height: 100),
            styleMask: [.titled], backing: .buffered, defer: true
        )
        window.isReleasedWhenClosed = false
        let field = ThemedSearchField(placeholder: "Filter")
        field.frame = NSRect(x: 10, y: 10, width: 200, height: 22)
        window.contentView?.addSubview(field)
        field.controlSize = .small
        field.accessibilityID("file-browser.filter")
        let cell = try #require(field.cell as? NSSearchFieldCell)
        // What an assistive client reads: the elements AppKit publishes for
        // the cell's buttons, not the button cells themselves.
        let published = (cell.accessibilityChildren() ?? []).compactMap { element in
            (element as? NSObject)?.accessibilityAttributeValue(.identifier) as? String
        }
        #expect(published.contains("file-browser.filter.search"), "published: \(published), cell: \(String(describing: cell.searchButtonCell?.accessibilityIdentifier()))")
        #expect(!published.contains("file-browser.filter"))
    }

    @Test("an untagged search field's buttons are labelled but carry no identifier")
    func untaggedSearchFieldButtonsAreLabelled() {
        let cell = ThemedSearchField().cell as? NSSearchFieldCell
        #expect(cell?.searchButtonCell?.accessibilityLabel() == "Search")
        #expect(cell?.cancelButtonCell?.accessibilityLabel() == "Clear")
        #expect(cell?.searchButtonCell?.accessibilityIdentifier() ?? "" == "")
    }

    @Test("a segment's frame ends where the next segment's begins")
    func segmentFramesDoNotOverlap() {
        let whole = NSRect(x: 0, y: 0, width: 75, height: 38)
        let forward = NSRect(x: 37.5, y: 1, width: 36.5, height: 36)
        let frames = BackForwardControl.clippedSegmentFrames([whole, forward])
        #expect(frames == [NSRect(x: 0, y: 0, width: 37.5, height: 38), forward])
        let apart = [NSRect(x: 0, y: 0, width: 30, height: 20), NSRect(x: 34, y: 0, width: 30, height: 20)]
        #expect(BackForwardControl.clippedSegmentFrames(apart) == apart)
    }

    @Test("an untagged back/forward control's segments carry no identifier")
    func untaggedBackForwardSegmentsHaveNoIdentifier() {
        let control = BackForwardControl(showsHistoryMenu: true)
        #expect(control.segmentElements.map { $0.accessibilityIdentifier() } == ["", "", ""])
        control.accessibilityID("editor.navigation")
        control.setAccessibilityIdentifier(nil)
        #expect(control.segmentElements.map { $0.accessibilityIdentifier() } == ["", "", ""])
    }
}
