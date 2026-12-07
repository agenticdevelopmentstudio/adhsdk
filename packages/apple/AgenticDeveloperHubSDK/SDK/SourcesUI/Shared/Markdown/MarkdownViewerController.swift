import Foundation
import AgenticDeveloperHubSDK

/// How a Markdown surface names its two text areas, the editable source and
/// the rendered preview, so that each is addressable on its own and two
/// surfaces in one window never share a name (applescript-read-write 1.9).
///
/// `prefix` is the surface's own key, the one its tab keys start with
/// (`notations-pane`, `document.<node id>`, `notes.editor`): the source is
/// `<prefix>.markdown.text` and the preview `<prefix>.preview.text`, beside
/// the tabs `<prefix>.markdown` and `<prefix>.preview`. The labels name what
/// is edited, `Markdown source of alpha.md`, or just `Markdown source` when
/// the host names nothing.
public enum MarkdownTextAccessibility {
    public static func sourceIdentifier(prefix: String) -> String { "\(prefix).markdown.text" }
    public static func previewIdentifier(prefix: String) -> String { "\(prefix).preview.text" }

    public static func sourceLabel(subject: String?) -> String { label("Markdown source", subject: subject) }
    public static func previewLabel(subject: String?) -> String { label("Markdown preview", subject: subject) }

    private static func label(_ base: String, subject: String?) -> String {
        guard let subject, !subject.isEmpty else { return base }
        return "\(base) of \(subject)"
    }
}

/// A read-only rendered markdown document.
///
/// It holds source, not an attributed string: re-rendering on a palette change
/// is what keeps a document in a themed window from going stale, and the
/// renderer is cheap enough that caching would be the more complicated option.
@MainActor
public final class MarkdownViewerController: PlatformViewController {

    let pane: MarkdownTextPane
    private let renderer: MarkdownDocumentRenderer

    public var palette: SemanticPalette {
        didSet { refresh() }
    }

    public var content: String = "" {
        didSet { refresh() }
    }

    public init(palette: SemanticPalette, highlighter: (any CodeHighlighter)? = nil) {
        self.palette = palette
        self.renderer = MarkdownDocumentRenderer(highlighter: highlighter)
        self.pane = MarkdownTextPane(editable: false)
        super.init(nibName: nil, bundle: nil)
        setTextAccessibility(prefix: "markdown-viewer", subject: nil)
    }

    /// Names the rendered text `<prefix>.preview.text`, `Markdown preview of
    /// <subject>` (`MarkdownTextAccessibility`). A viewer on its own is
    /// `markdown-viewer.preview.text` until its host names it.
    public func setTextAccessibility(prefix: String, subject: String?) {
        pane.setTextAccessibility(
            identifier: MarkdownTextAccessibility.previewIdentifier(prefix: prefix),
            label: MarkdownTextAccessibility.previewLabel(subject: subject))
    }

    /// The rendered text's identifier, for a host's tests.
    public var textAccessibilityIdentifier: String? { pane.textAccessibilityIdentifier }

    @available(*, unavailable)
    required init?(coder: NSCoder) { fatalError("init(coder:) is not supported") }

    public override func loadView() {
        view = pane
        refresh()
    }

    private func refresh() {
        guard isViewLoaded else { return }
        pane.applyTheme(palette)
        pane.setAttributedText(renderer.render(
            content,
            palette: palette,
            textColor: palette.platformColor(.primaryText)))
    }
}
