"""The record store: dated, versioned, never-removed records in three tables.

``records`` holds one row for a project, kind and ref; ``record_versions`` one
row for each content a record has had; ``record_links`` ties a derived record
to the content of the raw record it came from. The first two are aligned with
the backend's ``content.markdown`` and ``content.markdown_versions``: a column
the backend has carries the backend's name. The store holds no column the
backend fills itself, and reads no table but its own three.

``open_store`` brings a database to the store's schema, through the helper's
migrations and under the store's own namespace. Every other function works
inside the caller's transaction and never ends it: after a write, the caller
decides whether it stays.
"""
from __future__ import annotations

import hashlib
import json
import sqlite3
import uuid
from typing import Any, Dict, Iterable, List, Mapping, Optional, Set

from apt_local import clock as _clock
from apt_local.migrations import Clock, Migration, apply_migrations

# The namespace the store's schema version is kept under in the helper's ledger.
NAMESPACE = "apt_local.records"

# What upsert returns.
INSERTED = "inserted"
UNCHANGED = "unchanged"
UPDATED = "updated"
REVIVED = "revived"

# What link_reason returns when a derived record no longer rests on its links.
REASON_CHANGED = "a record it rests on changed"
REASON_REMOVED = "a record it rests on was removed"

# Column order is the order the recipe lists; `deleted_at` is null while a
# record is live, and nothing else says whether it is.
_CREATE_RECORDS = """
CREATE TABLE records (
    id              TEXT PRIMARY KEY NOT NULL,
    project_id      TEXT NOT NULL DEFAULT '',
    layer           TEXT NOT NULL DEFAULT 'raw',
    kind            TEXT NOT NULL,
    ref             TEXT NOT NULL DEFAULT '',
    source_key      TEXT NOT NULL,
    title           TEXT NOT NULL DEFAULT '',
    content         TEXT NOT NULL DEFAULT '',
    content_hash    TEXT NOT NULL,
    size_bytes      INTEGER NOT NULL DEFAULT 0,
    frontmatter     TEXT NOT NULL DEFAULT '{}',
    visibility      TEXT NOT NULL DEFAULT 'private',
    stage           TEXT NOT NULL DEFAULT 'draft',
    current_version INTEGER NOT NULL DEFAULT 1,
    occurred_at     TEXT NOT NULL DEFAULT '',
    changed_at      TEXT NOT NULL DEFAULT '',
    origin_uri      TEXT NOT NULL DEFAULT '',
    origin_rev      TEXT NOT NULL DEFAULT '',
    collector       TEXT NOT NULL DEFAULT '',
    seen_at         TEXT NOT NULL,
    created_at      TEXT NOT NULL,
    updated_at      TEXT NOT NULL,
    deleted_at      TEXT,
    UNIQUE (project_id, kind, ref)
)
"""

_CREATE_RECORD_VERSIONS = """
CREATE TABLE record_versions (
    id           TEXT PRIMARY KEY NOT NULL,
    document_id  TEXT NOT NULL,
    version      INTEGER NOT NULL,
    content      TEXT NOT NULL,
    content_hash TEXT NOT NULL,
    size_bytes   INTEGER NOT NULL DEFAULT 0,
    frontmatter  TEXT NOT NULL DEFAULT '{}',
    title        TEXT NOT NULL DEFAULT '',
    created_at   TEXT NOT NULL,
    UNIQUE (document_id, version)
)
"""

_CREATE_RECORD_LINKS = """
CREATE TABLE record_links (
    derived_id TEXT NOT NULL,
    raw_id     TEXT NOT NULL,
    raw_hash   TEXT NOT NULL,
    PRIMARY KEY (derived_id, raw_id)
)
"""

_CREATE_INDEXES = (
    "CREATE INDEX idx_records_project_kind ON records (project_id, kind)",
    "CREATE INDEX idx_records_source_key ON records (source_key)",
)


def _create_tables(conn: sqlite3.Connection) -> None:
    """Migration 1: the three tables and the two indexes, on a database with none."""
    conn.execute(_CREATE_RECORDS)
    conn.execute(_CREATE_RECORD_VERSIONS)
    conn.execute(_CREATE_RECORD_LINKS)
    for statement in _CREATE_INDEXES:
        conn.execute(statement)


MIGRATIONS = (Migration(1, _create_tables),)


def open_store(conn: sqlite3.Connection, *, clock: Optional[Clock] = None) -> List[int]:
    """Bring the connection's database to the store's schema; return the migrations applied.

    A database already there gets nothing and returns an empty list. The
    helper ends a transaction of its own for each migration it applies, so the
    connection must have none open (``MigrationTransactionError`` otherwise).
    ``clock`` gives the time recorded for each migration, ``utc_now`` when
    none is given.
    """
    return apply_migrations(conn, NAMESPACE, MIGRATIONS, clock=clock)


def upsert(
    conn: sqlite3.Connection,
    *,
    project_id: Optional[str],
    kind: str,
    ref: str,
    content: str,
    title: str = "",
    frontmatter: Optional[Mapping[str, Any]] = None,
    occurred_at: str = "",
    changed_at: str = "",
    origin_uri: str = "",
    origin_rev: str = "",
    collector: str = "",
    layer: str = "raw",
    scope: str = "",
    now: Optional[str] = None,
) -> str:
    """Insert or refresh the record of a project, kind and ref.

    Returns ``inserted`` for a new record, ``unchanged`` when the content's
    hash is the record's, ``updated`` when it differs, and ``revived`` when
    the record was tombstoned (whether or not the content differs). A new
    record and each change of content write a version row. ``layer`` and
    ``scope`` (the first part of ``source_key``) are used only for a new
    record.
    """
    time = _time(now)
    project = project_id or ""
    data = content.encode("utf-8")
    content_hash = hashlib.sha256(data).hexdigest()
    size = len(data)
    frontmatter_json = json.dumps(dict(frontmatter) if frontmatter else {})

    current = conn.execute(
        "SELECT id, content_hash, deleted_at FROM records"
        " WHERE project_id = ? AND kind = ? AND ref = ?",
        (project, kind, ref),
    ).fetchone()

    if current is None:
        record_id = str(uuid.uuid4())
        conn.execute(
            "INSERT INTO records"
            " (id, project_id, layer, kind, ref, source_key, title, content, content_hash,"
            "  size_bytes, frontmatter, current_version, occurred_at, changed_at, origin_uri,"
            "  origin_rev, collector, seen_at, created_at, updated_at, deleted_at)"
            " VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, 1, ?, ?, ?, ?, ?, ?, ?, ?, NULL)",
            (
                record_id, project, layer, kind, ref, _source_key(scope, project, kind, ref),
                title, content, content_hash, size, frontmatter_json, occurred_at, changed_at,
                origin_uri, origin_rev, collector, time, time, time,
            ),
        )
        _add_version(conn, record_id, 1, content, content_hash, size, frontmatter_json, title, time)
        return INSERTED

    record_id = current["id"]
    was_tombstoned = current["deleted_at"] is not None

    if current["content_hash"] == content_hash:
        conn.execute(
            "UPDATE records SET seen_at = ?, title = ?, frontmatter = ?, occurred_at = ?,"
            " changed_at = ?, origin_uri = ?, origin_rev = ? WHERE id = ?",
            (time, title, frontmatter_json, occurred_at, changed_at, origin_uri, origin_rev,
             record_id),
        )
        if was_tombstoned:
            # The tombstone going is a change of the record, so updated_at moves.
            conn.execute(
                "UPDATE records SET deleted_at = NULL, updated_at = ? WHERE id = ?",
                (time, record_id),
            )
            return REVIVED
        return UNCHANGED

    # One above the highest version row, not current_version + 1: the rows are
    # what must stay unique, whatever the record's column holds.
    version = conn.execute(
        "SELECT COALESCE(MAX(version), 0) + 1 FROM record_versions WHERE document_id = ?",
        (record_id,),
    ).fetchone()[0]
    _add_version(
        conn, record_id, version, content, content_hash, size, frontmatter_json, title, time
    )
    conn.execute(
        "UPDATE records SET content = ?, content_hash = ?, size_bytes = ?, title = ?,"
        " frontmatter = ?, current_version = ?, occurred_at = ?, changed_at = ?, origin_uri = ?,"
        " origin_rev = ?, collector = ?, seen_at = ?, updated_at = ?, deleted_at = NULL"
        " WHERE id = ?",
        (content, content_hash, size, title, frontmatter_json, version, occurred_at, changed_at,
         origin_uri, origin_rev, collector, time, time, record_id),
    )
    return REVIVED if was_tombstoned else UPDATED


def live_refs(conn: sqlite3.Connection, project_id: Optional[str], kind: str) -> Set[str]:
    """The ref of each live record of the project and kind."""
    rows = conn.execute(
        "SELECT ref FROM records WHERE project_id = ? AND kind = ? AND deleted_at IS NULL",
        (project_id or "", kind),
    ).fetchall()
    return {row["ref"] for row in rows}


def tombstone(conn: sqlite3.Connection, record_id: str, now: Optional[str] = None) -> int:
    """Mark a live record removed, keeping its content and versions.

    Returns 1 when the record was live, else 0: a record already tombstoned
    keeps the time of its first tombstone, and an unknown id changes nothing.
    """
    time = _time(now)
    cursor = conn.execute(
        "UPDATE records SET deleted_at = ?, updated_at = ? WHERE id = ? AND deleted_at IS NULL",
        (time, time, record_id),
    )
    return cursor.rowcount


def revive(conn: sqlite3.Connection, record_id: str, now: Optional[str] = None) -> int:
    """Clear a record's tombstone, keeping its content and versions.

    Returns 1 when the record was tombstoned, else 0.
    """
    time = _time(now)
    cursor = conn.execute(
        "UPDATE records SET deleted_at = NULL, updated_at = ?"
        " WHERE id = ? AND deleted_at IS NOT NULL",
        (time, record_id),
    )
    return cursor.rowcount


def tombstone_missing(
    conn: sqlite3.Connection,
    project_id: Optional[str],
    kind: str,
    seen_refs: Iterable[str],
    now: Optional[str] = None,
) -> int:
    """Tombstone the project and kind's live records whose ref is not in ``seen_refs``.

    Returns how many it tombstoned. All of them get the same time.
    """
    time = _time(now)
    seen = set(seen_refs)
    # The refs are compared here, not in the statement: a statement takes a
    # limited number of parameters, and a kind can have more refs than that.
    rows = conn.execute(
        "SELECT id, ref FROM records WHERE project_id = ? AND kind = ? AND deleted_at IS NULL",
        (project_id or "", kind),
    ).fetchall()
    count = 0
    for row in rows:
        if row["ref"] not in seen:
            count += tombstone(conn, row["id"], time)
    return count


def get(
    conn: sqlite3.Connection,
    project_id: Optional[str] = None,
    kind: Optional[str] = None,
    include_deleted: bool = False,
) -> List[Dict[str, Any]]:
    """Records as dicts, ordered by kind then ref.

    Only live records unless ``include_deleted``; only those of ``project_id``
    and of ``kind`` when given (``None`` means any; the empty string is the
    project of records that belong to none). ``frontmatter`` is a dict, and
    ``deleted_at`` is ``None`` for a live record.
    """
    sql = "SELECT * FROM records WHERE 1 = 1"
    params: List[Any] = []
    if project_id is not None:
        sql += " AND project_id = ?"
        params.append(project_id)
    if kind is not None:
        sql += " AND kind = ?"
        params.append(kind)
    if not include_deleted:
        sql += " AND deleted_at IS NULL"
    sql += " ORDER BY kind, ref"
    return [_as_dict(row) for row in conn.execute(sql, params).fetchall()]


def versions(conn: sqlite3.Connection, record_id: str) -> List[Dict[str, Any]]:
    """A record's version rows as dicts, lowest version first; ``frontmatter`` is a dict."""
    rows = conn.execute(
        "SELECT * FROM record_versions WHERE document_id = ? ORDER BY version", (record_id,)
    ).fetchall()
    return [_as_dict(row) for row in rows]


def link(conn: sqlite3.Connection, derived_id: str, raw_id: str) -> None:
    """Tie a derived record to a raw record, at the raw record's current content hash.

    A link already there for the pair is replaced. A raw id with no record is
    linked with an empty hash, which ``link_reason`` reports as removed.
    """
    row = conn.execute("SELECT content_hash FROM records WHERE id = ?", (raw_id,)).fetchone()
    conn.execute(
        "INSERT OR REPLACE INTO record_links (derived_id, raw_id, raw_hash) VALUES (?, ?, ?)",
        (derived_id, raw_id, row["content_hash"] if row is not None else ""),
    )


def link_reason(conn: sqlite3.Connection, derived_id: str) -> str:
    """Why a derived record no longer rests on what it was linked to.

    ``REASON_REMOVED`` when a linked record is tombstoned or has no row,
    ``REASON_CHANGED`` when one's content hash is no longer the link's, and an
    empty string when every linked record is live and unchanged (or there is
    no link).
    """
    rows = conn.execute(
        "SELECT l.raw_hash AS raw_hash, r.id AS id, r.content_hash AS content_hash,"
        " r.deleted_at AS deleted_at"
        " FROM record_links l LEFT JOIN records r ON r.id = l.raw_id"
        " WHERE l.derived_id = ?",
        (derived_id,),
    ).fetchall()
    # A removed record is reported before a changed one, whichever link holds it.
    reason = ""
    for row in rows:
        if row["id"] is None or row["deleted_at"] is not None:
            return REASON_REMOVED
        if row["content_hash"] != row["raw_hash"]:
            reason = REASON_CHANGED
    return reason


def counts(conn: sqlite3.Connection) -> List[Dict[str, Any]]:
    """Per project and kind: records live, records tombstoned, and their bytes.

    One dict for each ``project_id`` and ``kind`` that has a record, ordered
    by them, with the keys ``project_id``, ``kind``, ``live``, ``deleted`` and
    ``bytes``. ``bytes`` sums ``size_bytes`` over live and tombstoned records
    alike: a tombstoned record's content is still stored.
    """
    rows = conn.execute(
        "SELECT project_id, kind,"
        " SUM(CASE WHEN deleted_at IS NULL THEN 1 ELSE 0 END) AS live,"
        " SUM(CASE WHEN deleted_at IS NULL THEN 0 ELSE 1 END) AS deleted,"
        " SUM(size_bytes) AS bytes"
        " FROM records GROUP BY project_id, kind ORDER BY project_id, kind"
    ).fetchall()
    return [
        {
            "project_id": row["project_id"],
            "kind": row["kind"],
            "live": int(row["live"]),
            "deleted": int(row["deleted"]),
            "bytes": int(row["bytes"]),
        }
        for row in rows
    ]


def _time(now: Optional[str]) -> str:
    """The time a write records: the caller's, else the package clock's."""
    # Looked up on the module at each call, so the clock can be replaced.
    return now or _clock.utc_now()


def _source_key(scope: str, project_id: str, kind: str, ref: str) -> str:
    """``<scope>:<kind>:<ref>``: the caller's scope, else the project, else ``global``."""
    return f"{scope or project_id or 'global'}:{kind}:{ref}"


def _add_version(
    conn: sqlite3.Connection,
    record_id: str,
    version: int,
    content: str,
    content_hash: str,
    size: int,
    frontmatter_json: str,
    title: str,
    time: str,
) -> None:
    conn.execute(
        "INSERT INTO record_versions"
        " (id, document_id, version, content, content_hash, size_bytes, frontmatter, title,"
        "  created_at)"
        " VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?)",
        (str(uuid.uuid4()), record_id, version, content, content_hash, size, frontmatter_json,
         title, time),
    )


def _as_dict(row: sqlite3.Row) -> Dict[str, Any]:
    """A row as a dict, its ``frontmatter`` JSON text read into a dict."""
    out = dict(row)
    out["frontmatter"] = json.loads(out.get("frontmatter") or "{}")
    return out
