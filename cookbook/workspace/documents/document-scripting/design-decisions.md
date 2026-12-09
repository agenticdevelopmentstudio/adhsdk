
- **A scripted write is typing, not a save.** It goes through the editor so it
  can be undone and is autosaved like any edit. Cancelling the autosave so only
  `save` writes was rejected: the app has no unsaved-changes prompt, so a close
  or quit would lose the script's edits.
- **The text document coordinator owns `document`**, not the Document windows
  feature, because a document is as much a project window's tab as a Document
  window's; the windows feature owns only `document window`.
- **One element per file**, since every editor of a file shares one text
  document; a per-tab element would let two elements disagree about one file.
