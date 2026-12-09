The names below (`git window`, `git repository`, `git branch`, `git change`,
`git commit`, `pull request`, `gitWindows`, `gitRepositories`, `gitBranches`,
`gitChanges`, `gitCommits`, `pullRequests`, `current branch`, `operation`,
`busy`, `full name`, `current`, `upstream`, `ahead`, `behind`, `target`,
`start point`, `status`, `staged`, `conflicted`, `sha`, `subject`, `message`,
`author name`, `commit date`, `number`, `draft`, `head branch`, `base branch`,
`checks`, `review`, `commit`, `fetch`, `pull`, `push`, `stash`, `pop stash`,
`undo`, `refresh`, `merge`, `check out`, `show pull request`, `open in
browser`, `create pull request`) are the AppleScript dictionary vocabulary this
surface implements, its external interface.

- **one-feature**: every element and command MUST come from the Git window feature and its one sdef fragment, so an app composes all of it or none of it.
- **one-funnel**: every write MUST run through the window session's `perform(_:)` with the request the window's own views send; the surface MUST NOT run git itself.
- **answers-not-sheets**: a question the action would ask (a branch name, a stash message, a confirmation, a pull request form) MUST be answered by the script's values, never shown; a question the script cannot answer MUST fail the command with `errAEEventFailed` naming it, and nothing MUST change.
- **window-enumeration**: the application's git windows MUST be its open Git windows, recomputed on every read; a window's id MUST be its repository's.
- **window-make**: `make new git window with properties {path:P}` MUST open (or find) the window of the repository holding P, quietly, and answer it once it exists; a P in no repository MUST fail with `errAEEventFailed`; `path` MUST be refused once the window exists.
- **window-delete**: `delete` MUST close the window.
- **branch-enumeration**: a repository's git branches MUST be its local and remote branches, tags excluded, each with id `<repository id>:<full ref name>`.
- **branch-make**: `make new git branch … with properties {name:N}` MUST create N at HEAD, or at `start point` when given, and check it out, as New Branch does; a missing name or an unknown start point MUST fail.
- **branch-delete**: `delete` MUST delete the branch as Delete does; the checked-out branch MUST be refused; an unmerged branch's force confirmation MUST be declined and reported.
- **branch-current**: setting `current` to true MUST check the branch out; false MUST be refused.
- **branch-rename**: setting `name` of a local branch MUST rename it; a remote branch MUST be refused.
- **merge**: `merge B` MUST merge B into the checked-out branch, fast forward allowed; conflicts MUST leave the merge in progress, with `operation` reading `merge`.
- **changes**: a repository's git changes MUST be its staged then its unstaged files; setting `staged` MUST stage or unstage the file; deleting an unstaged change MUST discard it, and a staged one MUST be refused.
- **commits**: a repository's git commits MUST be the history its window shows, newest first, read only.
- **repository-commands**: `commit`, `fetch`, `pull`, `push`, `stash`, `pop stash`, `undo`, `refresh` and `create pull request` MUST act on the given repository, window or id, or the front Git window's repository; each MUST answer only once the action and the window's refresh end, with the action's failure as the script error.
- **commit**: `commit … with message M` MUST commit what is staged; nothing staged (without `amending`) or an empty message MUST fail; it MUST answer the new commit.
- **busy**: a write sent while the window runs another action MUST fail at once with `errAEEventFailed`.
- **pull-requests**: a repository's pull requests MUST be its window's Pull Requests list, none without a GitHub remote; `check out`, `show pull request` and `open in browser` MUST act on one; `create pull request` MUST fail without a GitHub remote and otherwise answer the new pull request.
- **never-foreground**: no read, write or command of this surface MUST bring the app, a window or the browser forward.
- **main-actor**: every read, write and command MUST run on the main actor.

