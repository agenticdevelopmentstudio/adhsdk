
| ID | Requirements | Input | Expected |
|----|--------------|-------|----------|
| document-scripting-001 | make-opens | `make new document with properties {path:P}`, P a scratch file | A Document window shows P; the reply is `document id P`. |
| document-scripting-002 | text-write-through-editor, modified | Set `text of document id P` to "x", then read `modified` | `modified` is true; the editor shows "x"; the file is unchanged until the autosave. |
| document-scripting-003 | save-writes-now | `save document id P` after a write | true; the file's contents are "x"; `modified` is false. |
| document-scripting-004 | window-documents-are-tabs | Read `documents of document window 1` | One document per tab, in tab order. |
| document-scripting-005 | delete-closes-tabs | `delete document id P` | Every tab on P closes; P is no longer a document. |
| document-scripting-006 | path-make-only | Set `path of document 1` | `-10006`. |
| document-scripting-007 | document-windows | `make new document window with properties {path:P}`, then `delete` it | The window opens, then closes. |
| document-scripting-008 | open-document-unchanged | `open document P` | P opens as before; the app is not made active. |
