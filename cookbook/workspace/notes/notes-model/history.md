
| Version | Date | Author | Summary |
|---------|------|--------|---------|
| 2.2.1 | 2027-01-01 | Mike Fullerton | Compliance cites guideline rules in place of the retired compliance checks |
| 2.2.0 | 2026-12-14 | Mike Fullerton | Application-suite phase 5: the Kitchen apps join the suite |
| 2.1.0 | 2026-12-08 | Mike Fullerton | Notes scripting: note, note folder and category elements; make, delete, duplicate, move, search and selection. |
| 2.0.0 | 2026-11-21 | Mike Fullerton | Note and MarkdownNoteMapping move to the Markdown tier; Note carries a version; NoteStorage is async with fetchNote(id:), a stale(current:) error and an ObservableNoteStorage change stream; NotesManager applies other writers' changes live and turns a stale save into a (conflicted copy) note. Folders go through the synchronous NoteTaxonomy: NoteTaxonomyProviding.taxonomy and NotesManager.taxonomy replace the MarkdownStore accessors (notesmanager-markdown-store-accessor becomes notesmanager-taxonomy-accessor), and NoteChange.taxonomyChanged and a resync post taxonomyDidChangeNotification (notesmanager-taxonomy-notification). |
| 1.1.4 | 2026-11-13 | Mike Fullerton | The notes list shows modified dates through the shared relative-date formatter. |
| 1.1.3 | 2026-10-04 | Mike Fullerton | Dropped the stray reference to the hub's notes client from the overview. |
| 1.1.2 | 2026-10-04 | Mike Fullerton | Legacy recipe citations restored to the legacy recipes' own adhsdk://recipes/ domains; the adhsdk://recipes/ form named nothing. |
| 1.1.1 | 2026-10-04 | Mike Fullerton | Removed the upward dependency on adh/hub/content/markdown-store (frontmatter depends-on and in-text links); the document store is described in plain terms. |
| 1.1.0 | 2026-09-27 | Mike Fullerton | Platform-neutral description; platform specifics in Platform Notes; moved to workspace/notes/. |
| 1.0.1 | 2026-09-25 | Mike Fullerton | Moved into the library cookbook; added Reference Implementations. |
| 1.0.0 | 2026-09-24 | Mike Fullerton | Initial creation |
