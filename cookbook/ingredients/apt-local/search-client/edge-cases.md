
- **A command killed by a signal** has a negative exit status in Python: `SearchFailed`.
- **A command that cannot load a library** is stopped by the system loader with text on stderr and no error event: `SearchFailed`, with the loader's last line in the reason.
- **Paths with spaces** need no quoting: the command is started from a list, with no shell.
- **An exception a caller's own runner raises** reaches the caller as it is.
- **No time limit**: a call waits as long as the command runs.

