import AppKit

/// A Document window, as Cocoa Scripting sees it: the shared one, whose tabs
/// are many files, or one of a file's own.
///
/// Holds the controller weakly, as `ScriptableProjectWindow` does: a script
/// can keep a reference to a window it then closes.
@MainActor
@objc(ScriptableDocumentWindow)
public final class ScriptableDocumentWindow: NSObject {

    public weak var controller: ComposableTabsWindowController?

    public init(controller: ComposableTabsWindowController) {
        self.controller = controller
        super.init()
    }

    /// The window's row id, which stays the window's across a relaunch.
    @objc var uniqueID: String { controller?.project.id.uuidString ?? "" }

    /// The window's title: the file its focused editor shows, or the shared
    /// window's name when it shows none.
    @objc var name: String {
        controller?.window?.title ?? controller?.project.displayName ?? ""
    }

    /// The file the window's focused editor shows; empty when none.
    @objc var documentWindowPath: String {
        tabs.first?.focusedEditor?.fileURL?.path ?? ""
    }

    /// The window's documents: the files its tabs show, in tab order.
    @objc var documents: [ScriptableDocument] {
        DocumentScripting.documents(in: tabs)
    }

    private var tabs: [DocumentTabsViewController] {
        controller.map(DocumentScripting.tabsControllers(in:)) ?? []
    }

    public override nonisolated var objectSpecifier: NSScriptObjectSpecifier? {
        applicationElementSpecifier(key: DocumentWindowsFeature.scriptingKey) { self.uniqueID }
    }
}
