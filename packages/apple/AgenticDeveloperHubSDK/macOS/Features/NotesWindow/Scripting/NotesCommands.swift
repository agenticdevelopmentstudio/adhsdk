import AppKit

extension MainActorScriptCommandBase {
    @MainActor
    fileprivate var notes: NotesCoordinator? {
        requireFeature(NotesCoordinator.self, unavailable: "Notes are not available.")
    }
}

@objc(ShowNotesCommand)
public final class ShowNotesCommand: MainActorScriptCommandBase {
    public override func performMain() -> Any? {
        notes?.showNotesWindow()
        return nil
    }
}

@objc(HideNotesCommand)
public final class HideNotesCommand: MainActorScriptCommandBase {
    public override func performMain() -> Any? {
        notes?.notesWindowController.dismiss()
        return nil
    }
}

@objc(ShowQuickNoteCommand)
public final class ShowQuickNoteCommand: MainActorScriptCommandBase {
    public override func performMain() -> Any? {
        notes?.showQuickNoteWindow()
        return nil
    }
}
