The Git windows' part of the shared scripting dictionary. A script can list,
open and close `git window`s; read each window's `git repository` (its path,
current branch, operation in progress and whether it is busy); make, delete
and rename its `git branch`es, check one out by setting `current` and merge one
with `merge`; stage and unstage its `git change`s by setting `staged` and
discard one by deleting it; read its `git commit`s; and run `commit`, `fetch`,
`pull`, `push`, `stash`, `pop stash`, `undo` and `refresh`. A repository with a
GitHub remote answers its `pull request`s, with `check out`, `show pull
request`, `open in browser` and `create pull request`. Every write runs the
window's own action, the one its menus and buttons send, with the script
answering the questions the window would ask, and none of it brings the app
forward.
