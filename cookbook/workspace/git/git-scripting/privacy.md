The repository a script reads is the one its window shows. Network actions
(fetch, pull, push, the pull request commands) reach the repository's own
remotes and GitHub through `git` and `gh`, as the window's buttons do. This
surface makes no network transmission of its own.
