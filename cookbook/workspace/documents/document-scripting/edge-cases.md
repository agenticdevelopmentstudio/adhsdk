
- A file shown in two tabs, or in a project window and a Document window, is one document; deleting it closes every tab.
- A Markdown file is a document like any other: its text goes through the Markdown editor.
- A document whose tab has never been shown has no loaded editor: writing its text fails rather than editing the file behind the editor.
- `save` with nothing modified replies true and writes nothing.
- A path given with `~` or through a symbolic link names the same document as its canonical path.
