
`apt_local.search` (`packages/local/src/apt_local/search.py`) is the Python side of the command specified in `cookbook/ingredients/semantic-search/search-command`. That recipe owns the protocol, what each field means and the exit codes; this one says how Python runs the command and what it gives back or raises.

It has the calls `index` and `status`. The `search` call is added when the command has that operation; until then the module has no such function.

Like the rest of `apt_local` it uses only the standard library and runs on Python 3.9 and later (the SQLite helper's recipe, `cookbook/ingredients/apt-local/sqlite-database`, states those rules for the package).

