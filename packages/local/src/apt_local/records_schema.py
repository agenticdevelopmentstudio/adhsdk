"""The record store's tables: the statements that create them.

Kept apart from ``apt_local.records`` so that the adopting of the earlier
tables (``apt_local.legacy_records``) rebuilds a table from the same statement
a new database gets, and the two can never differ.
"""
from __future__ import annotations

import sqlite3

# Column order is the order the recipe lists; `deleted_at` is null while a
# record is live, and nothing else says whether it is.
CREATE_RECORDS = """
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

CREATE_RECORD_VERSIONS = """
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

CREATE_RECORD_LINKS = """
CREATE TABLE record_links (
    derived_id TEXT NOT NULL,
    raw_id     TEXT NOT NULL,
    raw_hash   TEXT NOT NULL,
    PRIMARY KEY (derived_id, raw_id)
)
"""

# The indexes of `records`, by name.
RECORDS_INDEXES = {
    "idx_records_project_kind": "CREATE INDEX idx_records_project_kind ON records (project_id, kind)",
    "idx_records_source_key": "CREATE INDEX idx_records_source_key ON records (source_key)",
}


def create_records_indexes(conn: sqlite3.Connection) -> None:
    """The two indexes of ``records``, on a ``records`` table that has neither."""
    for statement in RECORDS_INDEXES.values():
        conn.execute(statement)


def create_tables(conn: sqlite3.Connection) -> None:
    """The three tables and the two indexes, on a database with none of them."""
    conn.execute(CREATE_RECORDS)
    conn.execute(CREATE_RECORD_VERSIONS)
    conn.execute(CREATE_RECORD_LINKS)
    create_records_indexes(conn)
