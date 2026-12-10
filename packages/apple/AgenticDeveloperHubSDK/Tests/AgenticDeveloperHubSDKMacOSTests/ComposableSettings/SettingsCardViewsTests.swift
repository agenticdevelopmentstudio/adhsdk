import AppKit
import Foundation
import SwiftUI
import Testing

import AgenticDeveloperHubSDKCore
@testable import AgenticDeveloperHubSDKMacOS

/// The SwiftUI half of the panel vocabulary, hosted the way a panel hosts it.
///
/// The invariant these guard is the one that broke the settings window twice:
/// **panel content never sizes the window.** `NSHostingView` defaults to
/// `.standardBounds`, which installs *required* min/max constraints from the
/// SwiftUI content — and since the detail pane pins a panel to its edges, those
/// become the window's, collapsing it to a stack of cards' ideal height. So a
/// hosted panel must carry an intrinsic size (which is only a preference) and
/// no size constraints of its own.
@Suite("SettingsCardViews")
@MainActor
struct SettingsCardViewsTests {

    private struct SampleContent: View {

        @State var search = ""

        var body: some View {
            VStack(alignment: .leading, spacing: 20) {
                ComposableSettings.SettingsGroup("Skipped Folders") {
                    ComposableSettings.SettingsCardRow { Text("Library") }
                    ComposableSettings.SettingsCardDivider()
                    ComposableSettings.SettingsCardRow { Text("Applications") }
                }
                ComposableSettings.SettingsGroup {
                    ComposableSettings.SettingsCardRow {
                        ComposableSettings.SettingsSearchField(
                            "Search file types", text: $search, accessibilityIdentifier: "sample.search")
                    }
                }
            }
            .settingsPanelInset()
        }
    }

    /// Lays the hosted content out at a realistic pane size, as the split does.
    private func hosted() -> NSView {
        let view = ComposableSettings.SettingsPanelViewController.hostingView(for: SampleContent())
        view.frame = NSRect(x: 0, y: 0, width: 480, height: 400)
        view.layoutSubtreeIfNeeded()
        return view
    }

    @Test("the vocabulary builds, and reports a real intrinsic height")
    func contentBuilds() {
        let view = hosted()
        let size = view.intrinsicContentSize
        #expect(size.height > 0, "cards that measure nothing are cards that drew nothing")
        #expect(size.height < 400, "the sample is shorter than the pane it was given")
    }

    @Test("a hosted panel carries no size constraints of its own")
    func hostingCarriesNoSizeConstraints() {
        let view = hosted()
        // Its intrinsic size is a hugging preference the window outranks;
        // any other width or height (required, or the 501 a hosting
        // controller's preferred size adds) would size the window.
        let sizing = view.constraints.filter {
            ($0.firstAttribute == .width || $0.firstAttribute == .height)
                && $0.priority > .windowSizeStayPut && !Self.isIntrinsic($0)
        }
        #expect(sizing.isEmpty, "a width/height here is the window's, not the panel's")
        let hosted = view.subviews.first
        let hostedSizing = hosted?.constraints.filter {
            $0.firstItem === hosted && ($0.firstAttribute == .width || $0.firstAttribute == .height)
        } ?? []
        #expect(hosted != nil)
        #expect(hostedSizing.isEmpty, "the hosting view inside adds no size constraints either")
    }

    /// AppKit's constraint for an intrinsic size, which hugs and resists
    /// compression at the view's own priorities and is never required.
    private static func isIntrinsic(_ constraint: NSLayoutConstraint) -> Bool {
        String(describing: type(of: constraint)) == "NSContentSizeLayoutConstraint"
    }

    /// Wrapping text in a narrow pane, or at a large text size, is taller
    /// than its unwrapped ideal: measured at the ideal, the content spilled
    /// past the view's top edge and its first heading could not be reached.
    private struct WrappingContent: View {
        var body: some View {
            VStack(alignment: .leading, spacing: 12) {
                Text("Heading")
                Text(String(repeating: "A long explanation that wraps in a narrow pane. ", count: 6))
                Spacer(minLength: 0)
            }
            .padding(20)
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        }
    }

    /// Held to `width` the way `PanelScrollView` holds it, by a constraint
    /// in a container: a view with no superview is sized by nothing.
    private func intrinsicHeight(atWidth width: CGFloat) -> CGFloat {
        let view = ComposableSettings.SettingsPanelViewController.hostingView(for: WrappingContent())
        let container = NSView(frame: NSRect(x: 0, y: 0, width: width, height: 2000))
        container.addSubview(view)
        NSLayoutConstraint.activate([
            view.topAnchor.constraint(equalTo: container.topAnchor),
            view.leadingAnchor.constraint(equalTo: container.leadingAnchor),
            view.widthAnchor.constraint(equalToConstant: width)
        ])
        container.layoutSubtreeIfNeeded()
        return view.intrinsicContentSize.height
    }

    @Test("a hosted panel's height is its content's at the width it is given")
    func heightFollowsWidth() {
        let narrow = intrinsicHeight(atWidth: 200)
        let wide = intrinsicHeight(atWidth: 900)
        #expect(narrow > wide, "the narrow pane wraps to more lines, so it must be taller")
        #expect(narrow > 150, "six wrapped sentences at 200 pt are well over one line: \(narrow)")
    }

    @Test("content that scrolls itself keeps a plain hosting view")
    func selfScrollingContentIsPlainHosting() {
        let view = ComposableSettings.SettingsPanelViewController.hostingView(
            for: SampleContent(), scrollsItself: true)
        #expect((view as? NSHostingView<SampleContent>)?.sizingOptions == [.intrinsicContentSize])
    }

    @Test("the search field is the system's, so the sidebar's and a panel's match")
    func searchFieldIsNative() {
        let view = hosted()
        #expect(firstSearchField(in: view) != nil)
    }

    @Test("the search field carries the accessibility identifier it was given")
    func searchFieldIsIdentified() {
        let view = hosted()
        #expect(firstSearchField(in: view)?.accessibilityIdentifier() == "sample.search")
    }

    private func firstSearchField(in view: NSView) -> NSSearchField? {
        if let field = view as? NSSearchField { return field }
        for subview in view.subviews {
            if let field = firstSearchField(in: subview) { return field }
        }
        return nil
    }
}
