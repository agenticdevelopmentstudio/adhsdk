
- **A library with an entry function, and a thin executable.** A test runs the whole command in its own process with a fake embedder, and a native tool can call the command without starting one.
- **An operation that is not built is refused, never answered.** An empty answer would read as an empty index.
- **`status` reports a model that does not load instead of failing.** Its caller is asking what state things are in, and the model's failure is part of the answer.
- **A value that starts with `--` is a missing value.** Otherwise `--db --ids` would create a database file named `--ids`.

