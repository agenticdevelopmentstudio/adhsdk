
- **The database's directory does not exist**: exit 4; the command makes no directory.
- **The file is not a SQLite database**: exit 4.
- **A model path that does not exist**: for `status`, status-model-failure.
- **A run at a terminal**: `status` does not wait for input (status-ignores-stdin).

