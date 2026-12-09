
The `document` and `document window` elements of the shared scripting
dictionary. A document is a file open in a Document pane: a tab of a Document
window or of a project window's Document pane, one element per file however
many editors show it. A script can list the documents of the application, of
a document window (its tabs) and of a project window (its Document panes'
tabs, in every tab of the window); read a document's name, path, text and
whether it is modified; replace its text, which the editor applies as a paste
over everything would be; write it with `save`; open one with `make`; and
close it with `delete`. A document window can be listed, made on a file and
closed. `open document` keeps working unchanged, and none of it brings the
app forward.
