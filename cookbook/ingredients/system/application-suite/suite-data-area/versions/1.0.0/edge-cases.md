
- A sandboxed process's `NSHomeDirectory()` is its container; the real home is read from the user database so the path does not change with sandboxing.
- Two processes opening one app's database at once: the file is created atomically (see the app database ingredient), so neither truncates the other's.
