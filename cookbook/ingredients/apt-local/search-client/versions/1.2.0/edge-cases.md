
- **A command killed by a signal** has a negative exit status in Python: `SearchFailed`.
- **A command that cannot load a library** is stopped by the system loader with text on stderr and no error event: `SearchFailed`, with the loader's last line in the reason.
- **Paths with spaces** need no quoting: the command is started from a list, with no shell.
- **Text with half of a surrogate pair**, which a Python `str` can hold: it is written as JSON writes it, and the command refuses the line: `SearchFailed`.
- **No documents**: the command is run with no line, and it removes every document. A caller that does not want that checks first.
- **An exception a caller's own runner raises** reaches the caller as it is.
- **No time limit**: a call waits as long as the command runs.

