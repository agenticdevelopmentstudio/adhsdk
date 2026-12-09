- **The script answers the window's questions.** A write swaps the session's
  presenter for one that answers from the script's values for that one action,
  so the script runs exactly the code the menus run, and a question it did not
  answer is a script error rather than a sheet.
- **Ids carry their window.** Every element's id starts with its repository's
  (its window's) id, so a branch or change names one repository even with
  several windows open.
- **Pending elements.** `make`, `set` and `delete` are synchronous in Cocoa
  Scripting; the git action is not, so the element holds the action's task
  and the command waits for it before answering.
- **No rebase editor.** An interactive rebase needs its editor; a script
  cannot answer it, so the surface has no rebase command.
