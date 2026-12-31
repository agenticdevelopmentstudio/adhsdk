"""Adopt the earlier record tables: rebuild them in the record store's shape.

The earlier tables are narratives' ``records``, ``record_versions`` and
``record_links`` at its schema version 9. ``records`` and ``record_versions``
are rebuilt with every row kept; ``record_links`` already has the store's
shape and is left as it is. The recipe's "Adopting the earlier tables" says
what becomes of each column.

``adopt`` runs inside the transaction the migrations helper gives a migration
and never ends it, so a failure anywhere leaves the database as it was. A
table is rebuilt under its own name (copied aside, dropped, created again,
filled from the copy) and never renamed: SQLite rewrites other tables'
``REFERENCES`` clauses when their target is renamed, and the clauses that name
``records`` must go on naming it.
"""
from __future__ import annotations

import sqlite3
import uuid
from typing import Dict, FrozenSet, List, Mapping, Optional, Tuple

from apt_local import records_schema
from apt_local.migrations import MigrationError

EARLIER_COLUMNS: Mapping[str, FrozenSet[str]] = {
    "records": frozenset(
        {
            "id", "project_id", "layer", "kind", "ref", "source_key", "title", "content",
            "content_hash", "size_bytes", "meta", "occurred_at", "changed_at", "origin_uri",
            "origin_rev", "collector", "gathered_at", "seen_at", "updated_at", "deleted_at",
        }
    ),
    "record_versions": frozenset(
        {"record_id", "version", "content", "content_hash", "title", "meta", "created_at"}
    ),
    "record_links": frozenset({"derived_id", "raw_id", "raw_hash"}),
}

# Narratives' two indexes on `records`, as SQLite keeps them in `sqlite_master`
# (it drops the `IF NOT EXISTS` narratives writes). The rebuilt table gets the
# store's own two, which have the same names, columns and kind, so an index on
# the earlier `records` is let go only when it is one of these by its
# definition, not by its name alone.
NARRATIVES_RECORDS_INDEXES: Mapping[str, str] = {
    "idx_records_project_kind": "CREATE INDEX idx_records_project_kind ON records(project_id, kind)",
    "idx_records_source_key": "CREATE INDEX idx_records_source_key ON records(source_key)",
}

# The two tables that are rebuilt, and the name each one's rows are copied to
# while it is. A copy lives only inside the migration's transaction.
_COPIES = {
    "records": "apt_local_legacy_records",
    "record_versions": "apt_local_legacy_record_versions",
}

# What a reference to a rebuilt table does to its own rows when the table is
# dropped with foreign-key enforcement on.
_ROW_CHANGING_ACTIONS = ("CASCADE", "SET NULL", "SET DEFAULT")

# How many rows the check of the text reads at a time, so a large database is
# never held in memory at once, and how many rows holding text that is not
# valid UTF-8 a refusal names for each column.
_TEXT_BATCH_ROWS = 500
_ROWS_NAMED = 5

# `visibility` and `stage` are not named, so each row takes the column's default.
# A record with no version row gets 0: no version 1 exists for it.
_COPY_RECORDS = f"""
INSERT INTO records
    (id, project_id, layer, kind, ref, source_key, title, content, content_hash, size_bytes,
     frontmatter, current_version, occurred_at, changed_at, origin_uri, origin_rev, collector,
     seen_at, created_at, updated_at, deleted_at)
SELECT
    r.id, r.project_id, r.layer, r.kind, r.ref, r.source_key, r.title, r.content, r.content_hash,
    r.size_bytes, r.meta,
    COALESCE((SELECT MAX(v.version) FROM record_versions v WHERE v.record_id = r.id), 0),
    r.occurred_at, r.changed_at, r.origin_uri, r.origin_rev, r.collector, r.seen_at,
    r.gathered_at, r.updated_at, NULLIF(r.deleted_at, '')
FROM {_COPIES["records"]} r
ORDER BY r.rowid
"""

# One row at a time, found by its rowid in the copy, with the new id the
# caller gives it. The content goes from table to table inside SQLite and its
# byte count is taken there too, so the content never passes through Python
# and its bytes are never decoded or re-encoded. In a UTF-8 database (the only
# kind adopted) a text value cast to a blob is its UTF-8 bytes.
_COPY_VERSION = f"""
INSERT INTO record_versions
    (id, document_id, version, content, content_hash, size_bytes, frontmatter, title, created_at)
SELECT ?, record_id, version, content, content_hash, length(CAST(content AS BLOB)), meta, title,
    created_at
FROM {_COPIES["record_versions"]}
WHERE rowid = ?
"""


class RecordTablesError(MigrationError):
    """The database's record tables are not ones the store can create or adopt."""


def find_earlier_tables(conn: sqlite3.Connection) -> bool:
    """True when the database holds the earlier tables, False when it holds none of the three.

    Raises ``RecordTablesError`` for anything between: one or two of the
    tables, or a table whose columns are not the earlier ones by name. Such
    tables may hold what a rebuild would drop, so nothing is guessed. The
    columns are read with ``PRAGMA table_xinfo``, which lists generated
    columns too, and a table with a generated column is refused: the rebuild
    would drop its definition.
    """
    found = {table: _column_names(conn, table) for table in EARLIER_COLUMNS}
    if not any(found.values()):
        return False
    wrong = []
    for table, columns in found.items():
        generated = _generated_columns(conn, table)
        if frozenset(columns) != EARLIER_COLUMNS[table] or generated:
            listed = ", ".join(columns) if columns else "no such table"
            if generated:
                listed += f"; generated: {', '.join(generated)}"
            wrong.append(f"{table} ({listed})")
    if wrong:
        raise RecordTablesError(
            "the database has record tables that are neither the record store's own "
            "(no version is recorded for it) nor the earlier ones it can adopt: "
            + "; ".join(wrong)
        )
    return True


def adopt(conn: sqlite3.Connection) -> None:
    """Rebuild the earlier ``records`` and ``record_versions`` in the store's shape.

    Call it only when ``find_earlier_tables`` returned True, inside a
    transaction; it never ends the transaction. Every row is kept. Raises
    ``RecordTablesError``, before anything changes, when the rebuild would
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
    """Copy the table's rows to its copy table and drop it; return the copy's name."""
    copy = _COPIES[table]
    conn.execute(f"CREATE TABLE {copy} AS SELECT * FROM {table}")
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
    """Raise ``RecordTablesError`` when dropping a rebuilt table would lose something.

    Dropping a table drops its triggers and indexes with it and, with
    foreign-key enforcement on, runs the ``ON DELETE`` action of every
    reference to it. The store puts back only its own two indexes, so an
    index on ``records`` is let go only when its definition is one of
    narratives' two. A version's byte count is taken inside SQLite, which is
    the UTF-8 count only in a UTF-8 database, so a database in another text
    encoding is refused too. So are a foreign key the rebuilt tables would
    leave without its parent key (``_references_the_rebuild_breaks``) and an
    earlier table declared ``WITHOUT ROWID``, found before the text check,
    which reads each table's rows by their rowids.
    """
    problems: List[str] = []
    rebuilt = tuple(_COPIES)
    encoding = conn.execute("PRAGMA encoding").fetchone()[0]
    if encoding != "UTF-8":
        problems.append(f"the database's text encoding is {encoding}, not UTF-8")
    for copy in _COPIES.values():
        if _column_names(conn, copy):
            problems.append(f"a table is already named {copy}")
    rows = conn.execute(
        "SELECT type, name, tbl_name, sql FROM sqlite_master"
        " WHERE type IN ('trigger', 'index') AND sql IS NOT NULL AND tbl_name IN (?, ?)"
        " ORDER BY name",
        rebuilt,
    ).fetchall()
    for kind, name, table, sql in rows:
        if kind == "index" and table == "records" and _is_narratives_index(name, sql):
            continue
        problems.append(f"the {kind} {name} on {table} would be dropped")
    problems.extend(_views_and_triggers_naming(conn, rebuilt))
    problems.extend(_references_the_rebuild_breaks(conn))
    rowless = [table for table in EARLIER_COLUMNS if _is_without_rowid(conn, table)]
    for table in rowless:
        problems.append(f"{table} is declared WITHOUT ROWID, and the store's tables have a rowid")
    if encoding == "UTF-8" and not rowless:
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


def _views_and_triggers_naming(conn: sqlite3.Connection, rebuilt: Tuple[str, ...]) -> List[str]:
    """One line for each view, and each trigger on another table, whose SQL names a rebuilt table.

    A name is matched as a whole word, letter case ignored. A trigger on a
    rebuilt table itself is refused as one the rebuild would drop.
    """
    rows = conn.execute(
        "SELECT type, name, tbl_name, sql FROM sqlite_master"
        " WHERE type IN ('view', 'trigger') AND sql IS NOT NULL ORDER BY name"
    ).fetchall()
    problems = []
    for kind, name, table, sql in rows:
        if kind == "trigger" and table in rebuilt:
            continue
        named = sorted(set(rebuilt) & _words(sql))
        if named:
            problems.append(
                f"the {kind} {name} names {' and '.join(named)}, whose columns adopting renames"
            )
    return problems


def _references_the_rebuild_breaks(conn: sqlite3.Connection) -> List[str]:
    """One line for each foreign key, in a table other than the three, that the rebuild breaks.

    The rebuilt ``record_versions`` has neither the earlier primary key
    ``(record_id, version)`` nor a ``record_id`` column, so every reference
    to it breaks, whatever parent columns it names. The rebuilt ``records``
    keeps ``id`` as its primary key, so a reference naming no parent column
    (which means ``id``) or exactly ``id`` holds, and any other does not.
    Enforcement being on or off does not matter: a broken key fails every
    later write to its table once enforcement is on.
    """
    earlier = frozenset(EARLIER_COLUMNS)
    problems = []
    for child, parent, parent_columns, _action in _references(conn, tuple(_COPIES)):
        if child.casefold() in earlier:
            continue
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


def _is_without_rowid(conn: sqlite3.Connection, table: str) -> bool:
    """True when the table is declared ``WITHOUT ROWID``.

    Such a table always has a primary-key index (``PRAGMA index_list``
    origin ``pk``), and that index alone carries no rowid entry (a row whose
    ``cid`` is -1 in ``PRAGMA index_xinfo``); in a rowid table every index
    carries one. Read from SQLite's own description of the table, so no text
    in the table's statement can be mistaken for the clause.
    """
    for row in conn.execute(f"PRAGMA index_list({_quoted(table)})").fetchall():
        # seq, name, unique, origin, partial
        if row[3] != "pk":
            continue
        entries = conn.execute(f"PRAGMA index_xinfo({_quoted(row[1])})").fetchall()
        # seqno, cid, name, desc, coll, key
        if not any(entry[1] == -1 for entry in entries):
            return True
    return False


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
    for table in EARLIER_COLUMNS:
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


def _is_narratives_index(name: str, sql: str) -> bool:
    """True when the index is one of narratives' two on ``records``, by its definition."""
    expected = NARRATIVES_RECORDS_INDEXES.get(name)
    return expected is not None and _normalized_sql(sql) == _normalized_sql(expected)


def _normalized_sql(sql: str) -> str:
    """The statement with its whitespace normalized and its letters in one case."""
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


def _generated_columns(conn: sqlite3.Connection, table: str) -> List[str]:
    """The names of the table's columns that ``PRAGMA table_xinfo`` marks hidden (generated)."""
    rows = conn.execute(f"PRAGMA table_xinfo({_quoted(table)})").fetchall()
    # cid, name, type, notnull, dflt_value, pk, hidden
    return [row[1] for row in rows if row[6] != 0]


def _count(conn: sqlite3.Connection, table: str) -> int:
    return int(conn.execute(f"SELECT COUNT(*) FROM {table}").fetchone()[0])


def _quoted(name: str) -> str:
    """The name as a SQL identifier, whatever characters another tool's table has."""
    return '"' + name.replace('"', '""') + '"'


def _new_version_id() -> str:
    """The id of one adopted version row: a random UUID, 36 characters."""
    return str(uuid.uuid4())
