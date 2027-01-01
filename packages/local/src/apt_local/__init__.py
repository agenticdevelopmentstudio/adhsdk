"""apt_local: standard-library Python for local tools.

Import it from a checkout by putting ``packages/local/src`` on ``sys.path``;
nothing needs installing. Its modules:

- ``apt_local.database``: open a SQLite database at a path the caller gives.
- ``apt_local.migrations``: apply numbered migrations per namespace.
- ``apt_local.clock``: the UTC clock those use when the caller gives none.
- ``apt_local.records``: the record store, three tables aligned with the backend.
- ``apt_local.records_schema``: the statements that create the store's tables.
- ``apt_local.legacy_records``: the adopting of the tables the store replaces.
- ``apt_local.search``: run the ``semantic-search`` command and read its answers.
"""
