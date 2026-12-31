
A page can call `window.close()` on itself. This is the browser pane's answer:
which tabs a page may close, what happens to one it may not, and how a tab's
history is remembered so a navigated tab is still refused after an engine swap
or a relaunch. It follows the HTML rule for a script-closable window. A sign-in
popup or an extension's page closes its own tab; a tab the person browsed
through is theirs to close.

It has no view of its own. Closing a tab from its close button or File ▸ Close
Tab is the person's act and is never refused by this rule.

