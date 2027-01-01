"""Adopt the earlier record tables: rebuild them in the record store's shape.

The earlier tables are narratives' ``records``, ``record_versions`` and
``record_links`` at its schema version 9, recognised by their definitions
(``NARRATIVES_SCHEMA``). ``records`` and ``record_versions`` are rebuilt with
every row kept, each at the rowid it had; ``record_links`` already has the
store's shape and is left as it is. The recipe's "Adopting the earlier
tables" says what becomes of each column.

``adopt`` runs whole inside the transaction the migrations helper gives a
migration, never ends it and catches nothing: what a failure leaves in the
file and what reaches the caller are as the SQLite helper recipe's
failure-rolls-back says. A table is rebuilt under its own name (copied
aside, dropped, created again, filled from the copy) and never renamed: SQLite rewrites other tables'
``REFERENCES`` clauses when their target is renamed, and the clauses that name
``records`` must go on naming it.
"""
from __future__ import annotations

import sqlite3
import uuid
from typing import Dict, FrozenSet, List, Mapping, Optional, Tuple

from apt_local import records_schema
from apt_local.migrations import MigrationError

EARLIER_TABLES: Tuple[str, ...] = ("records", "record_versions", "record_links")

# Narratives' three record tables and its two indexes on `records` at its
# schema version 9, by name: the kind of object, the table it is on, and its
# statement as SQLite keeps it in `sqlite_master` (it drops the
# `IF NOT EXISTS` narratives writes). The earlier tables are adopted only when
# their definitions are these (see `find_earlier_tables`). The rebuilt
# `records` gets the store's own two indexes, which have the same names,
# columns and kind as narratives' two.
NARRATIVES_SCHEMA: Mapping[str, Tuple[str, str, str]] = {
    "records": (
        "table",
        "records",
        """CREATE TABLE records (
  id           TEXT PRIMARY KEY,
  project_id   TEXT NOT NULL DEFAULT '',
  layer        TEXT NOT NULL DEFAULT 'raw',
  kind         TEXT NOT NULL,
  ref          TEXT NOT NULL DEFAULT '',
  source_key   TEXT NOT NULL,
  title        TEXT NOT NULL DEFAULT '',
  content      TEXT NOT NULL DEFAULT '',
  content_hash TEXT NOT NULL,
  size_bytes   INTEGER NOT NULL DEFAULT 0,
  meta         TEXT NOT NULL DEFAULT '{}',
  occurred_at  TEXT NOT NULL DEFAULT '',
  changed_at   TEXT NOT NULL DEFAULT '',
  origin_uri   TEXT NOT NULL DEFAULT '',
  origin_rev   TEXT NOT NULL DEFAULT '',
  collector    TEXT NOT NULL DEFAULT '',
  gathered_at  TEXT NOT NULL,
  seen_at      TEXT NOT NULL,
  updated_at   TEXT NOT NULL,
  deleted_at   TEXT NOT NULL DEFAULT '',
  UNIQUE(project_id, kind, ref)
)""",
    ),
    "record_versions": (
        "table",
        "record_versions",
        """CREATE TABLE record_versions (
  record_id TEXT NOT NULL, version INTEGER NOT NULL,
  content TEXT NOT NULL, content_hash TEXT NOT NULL,
  title TEXT NOT NULL DEFAULT '', meta TEXT NOT NULL DEFAULT '{}', created_at TEXT NOT NULL,
  PRIMARY KEY(record_id, version)
)""",
    ),
    "record_links": (
        "table",
        "record_links",
        """CREATE TABLE record_links (
  derived_id TEXT NOT NULL, raw_id TEXT NOT NULL, raw_hash TEXT NOT NULL,
  PRIMARY KEY(derived_id, raw_id)
)""",
    ),
    "idx_records_project_kind": (
        "index",
        "records",
        "CREATE INDEX idx_records_project_kind ON records(project_id, kind)",
    ),
    "idx_records_source_key": (
        "index",
        "records",
        "CREATE INDEX idx_records_source_key ON records(source_key)",
    ),
}

# The two tables that are rebuilt, and the name each one's rows are copied to
# while it is. A copy lives only inside the migration's transaction.
_COPIES = {
    "records": "apt_local_legacy_records",
    "record_versions": "apt_local_legacy_record_versions",
}

# The copy's column that holds each row's rowid in the earlier table, so the
# rebuilt row gets the same one (a copy made by `CREATE TABLE ... AS SELECT`
# numbers its own rows afresh). The earlier tables' columns are narratives'
# (`find_earlier_tables`), and none of them has this name.
_SAVED_ROWID = "apt_local_rowid"

# What a reference to a rebuilt table does to its own rows when the table is
# dropped with foreign-key enforcement on.
_ROW_CHANGING_ACTIONS = ("CASCADE", "SET NULL", "SET DEFAULT")

# How many rows the check of the text reads at a time, so a large database is
# never held in memory at once, and how many rows holding text that is not
# valid UTF-8 a refusal names for each column.
_TEXT_BATCH_ROWS = 500
_ROWS_NAMED = 5

# `visibility` and `stage` are not named, so each row takes the column's default.
# A record with no version row gets 0: no version 1 exists for it. Each row
# keeps its rowid, gaps included, so anything keyed by it still finds it.
_COPY_RECORDS = f"""
INSERT INTO records
    (rowid, id, project_id, layer, kind, ref, source_key, title, content, content_hash,
     size_bytes, frontmatter, current_version, occurred_at, changed_at, origin_uri, origin_rev, collector,
     seen_at, created_at, updated_at, deleted_at)
SELECT
    r.{_SAVED_ROWID}, r.id, r.project_id, r.layer, r.kind, r.ref, r.source_key, r.title,
    r.content, r.content_hash, r.size_bytes, r.meta,
    COALESCE((SELECT MAX(v.version) FROM record_versions v WHERE v.record_id = r.id), 0),
    r.occurred_at, r.changed_at, r.origin_uri, r.origin_rev, r.collector, r.seen_at,
    r.gathered_at, r.updated_at, NULLIF(r.deleted_at, '')
FROM {_COPIES["records"]} r
ORDER BY r.rowid
"""

# One row at a time, found by the copy's own rowid, with the new id the caller
# gives it, at the rowid the row had in the earlier table. The content goes
# from table to table inside SQLite and its byte count is taken there too, so
# the content never passes through Python and its bytes are never decoded or
# re-encoded. In a UTF-8 database (the only kind adopted) a text value cast to
# a blob is its UTF-8 bytes.
_COPY_VERSION = f"""
INSERT INTO record_versions
    (rowid, id, document_id, version, content, content_hash, size_bytes, frontmatter, title,
     created_at)
SELECT {_SAVED_ROWID}, ?, record_id, version, content, content_hash,
    length(CAST(content AS BLOB)), meta, title, created_at
FROM {_COPIES["record_versions"]}
WHERE rowid = ?
"""


class RecordTablesError(MigrationError):
    """The database's record tables are not ones the store can create or adopt."""


def find_earlier_tables(conn: sqlite3.Connection) -> bool:
    """True when the database holds the earlier tables, False when it holds none of the three.

    The earlier tables are found by their whole definition, compared as
    ``_normalized_sql`` gives it. Every schema object whose table is one of
    the three (its ``tbl_name``, letter case ignored) must be one of
    ``NARRATIVES_SCHEMA`` with narratives' definition, or an index SQLite made
    for a key (one with no ``sql``), and each of the three tables must be
    there. Raises ``RecordTablesError`` naming each object that is not, for
    anything else: one or two of the tables, or a table, index or trigger on
    them defined in any other way (another column or constraint, a foreign
    key, a generated column, ``WITHOUT ROWID``, another tool's index). Such
    tables may hold what a rebuild would drop, so nothing is guessed.
    """
    rows = conn.execute(
        "SELECT type, name, tbl_name, sql FROM sqlite_master"
        " WHERE lower(tbl_name) IN (?, ?, ?) ORDER BY name",
        EARLIER_TABLES,
    ).fetchall()
    if not rows:
        return False
    wrong = []
    for kind, name, table, sql in rows:
        if kind == "index" and sql is None:
            continue
        expected = NARRATIVES_SCHEMA.get(name.casefold())
        if expected is not None and (kind, table.casefold()) == expected[:2] and (
            _normalized_sql(sql or "") == _normalized_sql(expected[2])
        ):
            continue
        where = f"the table {name}" if kind == "table" else f"the {kind} {name} on {table}"
        shown = " ".join((sql or "").split())
        wrong.append(f"{where} is not as narratives defines it ({shown})")
    present = {name.casefold() for kind, name, _table, _sql in rows if kind == "table"}
    wrong.extend(f"{table} (no such table)" for table in EARLIER_TABLES if table not in present)
    if wrong:
        raise RecordTablesError(
            "the database has record tables that are neither the record store's own "
            "(no version is recorded for it) nor narratives' earlier ones it can adopt: "
            + "; ".join(wrong)
        )
    return True


def adopt(conn: sqlite3.Connection) -> None:
    """Rebuild the earlier ``records`` and ``record_versions`` in the store's shape.

    Call it only when ``find_earlier_tables`` returned True, inside a
    transaction; it never ends the transaction. Every row is kept. Raises
    ``RecordTablesError``, before it writes anything, when the rebuild would
    lose something it does not own (see ``_refuse_what_a_rebuild_would_lose``).
    """
    _refuse_what_a_rebuild_would_lose(conn)
    # With enforcement on, dropping `records` breaks every row that references
    # it until the rebuilt rows, which have the same ids, are back. Deferring
    # moves the check to the commit. SQLite clears this pragma itself when the
    # transaction ends; with enforcement off it does nothing.
    conn.execute("PRAGMA defer_foreign_keys = ON")
    # `records` first: its current_version is read from the earlier version rows.
    _rebuild_records(conn)
    _rebuild_record_versions(conn)


def _rebuild_records(conn: sqlite3.Connection) -> None:
    copy = _copy_aside(conn, "records")
    conn.execute(records_schema.CREATE_RECORDS)
    conn.execute(_COPY_RECORDS)
    records_schema.create_records_indexes(conn)
    _drop_copy(conn, "records", copy)


def _rebuild_record_versions(conn: sqlite3.Connection) -> None:
    copy = _copy_aside(conn, "record_versions")
    conn.execute(records_schema.CREATE_RECORD_VERSIONS)
    rowids = [row[0] for row in conn.execute(f"SELECT rowid FROM {copy} ORDER BY rowid")]
    for rowid in rowids:
        conn.execute(_COPY_VERSION, (_new_version_id(), rowid))
    _drop_copy(conn, "record_versions", copy)


def _copy_aside(conn: sqlite3.Connection, table: str) -> str:
    """Copy the table's rows, each with its rowid, aside and drop the table; return the copy's name."""
    copy = _COPIES[table]
    conn.execute(f"CREATE TABLE {copy} AS SELECT rowid AS {_SAVED_ROWID}, * FROM {table}")
    conn.execute(f"DROP TABLE {table}")
    return copy


def _drop_copy(conn: sqlite3.Connection, table: str, copy: str) -> None:
    """Drop the copy, once the rebuilt table is seen to hold as many rows."""
    copied = _count(conn, copy)
    rebuilt = _count(conn, table)
    if rebuilt != copied:
        raise RecordTablesError(
            f"the rebuilt {table} holds {rebuilt} rows where the earlier one held {copied}"
        )
    conn.execute(f"DROP TABLE {copy}")


def _refuse_what_a_rebuild_would_lose(conn: sqlite3.Connection) -> None:
    """Raise ``RecordTablesError`` when the rebuild would lose or break something outside the three.

    ``find_earlier_tables`` has already seen that the three tables, and every
    index and trigger on them, are narratives' own, so what is checked here
    is what that comparison cannot see. A version's byte count is taken
    inside SQLite, which is the UTF-8 count only in a UTF-8 database, so a
    database in another text encoding is refused, and text that is not valid
    UTF-8 is refused because the store could not read it back. So are a
    view, a trigger on another table or a virtual table that names a rebuilt
    table (``_objects_naming``); a
    foreign key the rebuilt tables would leave without its parent key
    (``_references_the_rebuild_breaks``); and, with foreign-key enforcement
    on, a reference whose ``ON DELETE`` action would change its rows when a
    rebuilt table is dropped; and a name the rebuild creates that another
    schema object already holds (``_names_the_rebuild_creates_already_held``).
    """
    problems: List[str] = []
    rebuilt = tuple(_COPIES)
    encoding = conn.execute("PRAGMA encoding").fetchone()[0]
    if encoding != "UTF-8":
        problems.append(f"the database's text encoding is {encoding}, not UTF-8")
    problems.extend(_names_the_rebuild_creates_already_held(conn))
    problems.extend(_objects_naming(conn, rebuilt))
    problems.extend(_references_the_rebuild_breaks(conn))
    if encoding == "UTF-8":
        problems.extend(_text_that_is_not_utf8(conn))
    if conn.execute("PRAGMA foreign_keys").fetchone()[0]:
        for child, parent, _parent_columns, action in _references(conn, rebuilt):
            if action in _ROW_CHANGING_ACTIONS:
                problems.append(
                    f"{child} references {parent} with ON DELETE {action}, "
                    "which would change its rows"
                )
    if problems:
        raise RecordTablesError(
            "the earlier record tables cannot be adopted as they are: " + "; ".join(problems)
        )


def _names_the_rebuild_creates_already_held(conn: sqlite3.Connection) -> List[str]:
    """One line for each schema object holding a name the rebuild will create.

    Every object in ``sqlite_master`` is looked at, whatever its type, its
    name compared with letter case ignored, as SQLite compares names. A copy
    name (``_COPIES``) clashes with anything that holds it. An index name of
    the rebuilt ``records`` (``records_schema.RECORDS_INDEXES``) clashes with
    anything but narratives' index of that name on ``records``, which
    ``find_earlier_tables`` has seen is narratives' own and which is dropped
    with the table before the rebuilt one's is created.
    """
    copies = tuple(copy.lower() for copy in _COPIES.values())
    indexes = tuple(name.lower() for name in records_schema.RECORDS_INDEXES)
    names = copies + indexes
    # SQLite's lower() folds ASCII letters only, which is how it compares names.
    rows = conn.execute(
        "SELECT type, name, tbl_name, lower(name) FROM sqlite_master"
        f" WHERE lower(name) IN ({', '.join('?' for _ in names)}) ORDER BY name",
        names,
    ).fetchall()
    problems = []
    for kind, name, table, held in rows:
        if held in copies:
            problems.append(f"the {kind} {name} holds the name of a copy adopting makes")
        elif (kind, table.lower()) != NARRATIVES_SCHEMA.get(held, ("", "", ""))[:2]:
            problems.append(
                f"the {kind} {name} on {table} holds the name of an index the rebuilt records gets"
            )
    return problems


def _objects_naming(conn: sqlite3.Connection, rebuilt: Tuple[str, ...]) -> List[str]:
    """One line for each view, trigger on another table or virtual table whose SQL names a rebuilt table.

    A name is matched as a whole word, letter case ignored. A trigger on one
    of the three tables never reaches here: ``find_earlier_tables`` refuses it.
    A virtual table is a ``table`` row whose statement is ``CREATE VIRTUAL
    TABLE`` (``_is_virtual``), such as an FTS5 index whose ``content`` is
    ``records``. The tables a virtual table keeps its own data in (an FTS5
    table's ``_data``, ``_idx``, ``_content``, ``_docsize`` and ``_config``)
    are ordinary tables and are not looked at.
    """
    rows = conn.execute(
        "SELECT type, name, tbl_name, sql FROM sqlite_master"
        " WHERE type IN ('view', 'trigger', 'table') AND sql IS NOT NULL ORDER BY name"
    ).fetchall()
    problems = []
    for kind, name, _table, sql in rows:
        if kind == "table":
            if not _is_virtual(sql):
                continue
            kind = "virtual table"
        named = sorted(set(rebuilt) & _words(sql))
        if named:
            problems.append(
                f"the {kind} {name} names {' and '.join(named)}, whose columns adopting renames"
            )
    return problems


def _references_the_rebuild_breaks(conn: sqlite3.Connection) -> List[str]:
    """One line for each foreign key, in any table, that the rebuild breaks.

    Every table's keys are read, ``record_links`` among them (narratives'
    three tables declare none, and ``find_earlier_tables`` refuses one that
    does). The rebuilt ``record_versions`` has neither the earlier primary key
    ``(record_id, version)`` nor a ``record_id`` column, so every reference
    to it breaks, whatever parent columns it names. The rebuilt ``records``
    keeps ``id`` as its primary key, so a reference naming no parent column
    (which means ``id``) or exactly ``id`` holds, and any other does not.
    Enforcement being on or off does not matter: a broken key fails every
    later write to its table once enforcement is on.
    """
    problems = []
    for child, parent, parent_columns, _action in _references(conn, tuple(_COPIES)):
        named = f"({', '.join(parent_columns)})" if parent_columns else " (its primary key)"
        if parent == "record_versions":
            problems.append(
                f"{child} references record_versions{named}, whose primary key and"
                " record_id column adopting replaces"
            )
        elif parent_columns and tuple(c.casefold() for c in parent_columns) != ("id",):
            problems.append(
                f"{child} references records{named}, which is not its key id"
            )
    return problems


def _is_virtual(sql: str) -> bool:
    """True when the statement is ``CREATE VIRTUAL TABLE``, whatever its spacing and letter case."""
    return " ".join(sql.split()).casefold().startswith("create virtual table")


def _words(sql: str) -> FrozenSet[str]:
    """The statement's words: its runs of letters, digits and underscores, in one case."""
    letters = "".join(ch if ch.isalnum() or ch == "_" else " " for ch in sql.casefold())
    return frozenset(letters.split())


def _text_that_is_not_utf8(conn: sqlite3.Connection) -> List[str]:
    """One line for each column of the earlier tables holding text that is not valid UTF-8.

    Each value is read as its bytes (``CAST(... AS BLOB)``, so the module
    decodes nothing) and decoded here, ``_TEXT_BATCH_ROWS`` rows at a time.
    A line names the table, the column and up to ``_ROWS_NAMED`` rowids.
    """
    problems = []
    for table in EARLIER_TABLES:
        columns = _column_names(conn, table)
        cast = ", ".join(
            f"CASE WHEN typeof({_quoted(c)}) = 'text' THEN CAST({_quoted(c)} AS BLOB) END"
            for c in columns
        )
        statement = (
            f"SELECT rowid, {cast} FROM {_quoted(table)}"
            " WHERE ? IS NULL OR rowid > ? ORDER BY rowid LIMIT ?"
        )
        found: List[List[int]] = [[] for _ in columns]
        counts = [0 for _ in columns]
        last: Optional[int] = None
        while True:
            rows = conn.execute(statement, (last, last, _TEXT_BATCH_ROWS)).fetchall()
            for row in rows:
                for index, value in enumerate(tuple(row)[1:]):
                    if value is not None and not _is_utf8(value):
                        counts[index] += 1
                        if len(found[index]) < _ROWS_NAMED:
                            found[index].append(row[0])
            if len(rows) < _TEXT_BATCH_ROWS:
                break
            last = rows[-1][0]
        for column, count, rowids in zip(columns, counts, found):
            if count:
                named = ", ".join(str(rowid) for rowid in rowids)
                more = "" if count == len(rowids) else f" and {count - len(rowids)} more"
                problems.append(
                    f"{table}.{column} holds text that is not valid UTF-8, which the store"
                    f" could not read back, in {count} row{'s' if count != 1 else ''}"
                    f" (rowid {named}{more})"
                )
    return problems


def _is_utf8(data: bytes) -> bool:
    try:
        bytes(data).decode("utf-8")
    except UnicodeDecodeError:
        return False
    return True


def _normalized_sql(sql: str) -> str:
    """The statement with its whitespace collapsed, none around a parenthesis or a comma, in one case.

    Narratives' statements carry no SQL comment, so none is stripped: a
    definition with one differs from narratives' and is refused.
    """
    normalized = " ".join(sql.split())
    for mark in "(),":
        normalized = normalized.replace(" " + mark, mark).replace(mark + " ", mark)
    return normalized.casefold()


def _references(
    conn: sqlite3.Connection, parents: Tuple[str, ...]
) -> List[Tuple[str, str, Tuple[str, ...], str]]:
    """Each foreign key naming one of ``parents``, whatever its letter case.

    One tuple per key, however many columns it has: the referencing table,
    the parent (as it is spelled in ``parents``), the parent columns the key
    names (empty when it names none, meaning the parent's primary key), and
    its ON DELETE action.
    """
    by_case = {parent.casefold(): parent for parent in parents}
    tables = conn.execute(
        "SELECT name FROM sqlite_master WHERE type = 'table' ORDER BY name"
    ).fetchall()
    found = []
    for (child,) in tables:
        keys: Dict[int, List[Tuple[int, str, Optional[str], str]]] = {}
        for row in conn.execute(f"PRAGMA foreign_key_list({_quoted(child)})").fetchall():
            # id, seq, table, from, to, on_update, on_delete, match
            parent = by_case.get(str(row[2]).casefold())
            if parent is not None:
                keys.setdefault(row[0], []).append((row[1], parent, row[4], str(row[6]).upper()))
        for _key, columns in sorted(keys.items()):
            columns.sort()
            named = tuple(str(to) for _seq, _parent, to, _action in columns if to is not None)
            found.append((child, columns[0][1], named, columns[0][3]))
    return found


def _column_names(conn: sqlite3.Connection, table: str) -> List[str]:
    """The table's column names in order, generated ones too; empty when there is no such table."""
    return [row[1] for row in conn.execute(f"PRAGMA table_xinfo({_quoted(table)})").fetchall()]


def _count(conn: sqlite3.Connection, table: str) -> int:
    return int(conn.execute(f"SELECT COUNT(*) FROM {table}").fetchone()[0])


def _quoted(name: str) -> str:
    """The name as a SQL identifier, whatever characters another tool's table has."""
    return '"' + name.replace('"', '""') + '"'


def _new_version_id() -> str:
    """The id of one adopted version row: a random UUID, 36 characters."""
    return str(uuid.uuid4())
