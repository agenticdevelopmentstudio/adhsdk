
The `terminal session` element of the shared scripting dictionary, in one
feature and one sdef fragment, so the Kitchen, ADTerminal and ADGit answer
one vocabulary from one source. A session is reachable from the application
(every session: the terminal windows' first, then each project window's
terminal panes, in window order), from a project window (its panes'
sessions, in every tab) and from a pane (its own sessions). A script can
read a session's name, title, directory, branch, foreground process,
summary, scrollback and screen; rename it; show it; type into it with
`send text`; open one with `make new (terminal session)` (the parentheses are needed: the dictionary's older `new terminal session` command, whose name a saved script may use, would otherwise take the words); and close one with
`delete`. A private terminal's session is listed so a script can see that it
is there, and nothing more: the privacy UI is the one part of the apps that
scripting leaves out.
