"""A database in the shape narratives keeps its records in, for the adopting tests.

``build_legacy_database(path)`` makes a new database file that holds
narratives' ``records``, ``record_versions`` and ``record_links`` tables with
rows, one more narratives table whose column references ``records(id)``, and
``PRAGMA user_version`` 9. Nothing here imports narratives: the statements are
copied text.

Copied from the narratives repo at commit
fa9b110b564f0fcd856f7dc09292fba64b678403, file ``scripts/narratives/db.py``:
``LEGACY_RECORD_TABLES`` is lines 188-224 (the three tables and the two
indexes), ``LEGACY_FACT_RUNS`` is lines 24-42 (the table ``fact_runs`` and
its index), and ``LEGACY_OTHER_REFERENCING_TABLES`` is lines 44-68, 118-130
and 143-160 (the tables ``facts``, ``fact_labels`` and ``label_calls``, each
with a column that references ``records(id)``), all character for character.
"""
from __future__ import annotations

import hashlib
import sqlite3
from pathlib import Path
from typing import Any, Dict, List, Union

NARRATIVES_COMMIT = "fa9b110b564f0fcd856f7dc09292fba64b678403"
NARRATIVES_USER_VERSION = 9

LEGACY_RECORD_TABLES = """\
CREATE TABLE IF NOT EXISTS records (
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
);
CREATE INDEX IF NOT EXISTS idx_records_project_kind ON records(project_id, kind);
CREATE INDEX IF NOT EXISTS idx_records_source_key ON records(source_key);

CREATE TABLE IF NOT EXISTS record_versions (
  record_id TEXT NOT NULL, version INTEGER NOT NULL,
  content TEXT NOT NULL, content_hash TEXT NOT NULL,
  title TEXT NOT NULL DEFAULT '', meta TEXT NOT NULL DEFAULT '{}', created_at TEXT NOT NULL,
  PRIMARY KEY(record_id, version)
);

CREATE TABLE IF NOT EXISTS record_links (
  derived_id TEXT NOT NULL, raw_id TEXT NOT NULL, raw_hash TEXT NOT NULL,
  PRIMARY KEY(derived_id, raw_id)
);
"""

# The other table: narratives' `fact_runs`, whose `source_id` references `records(id)`.
REFERENCING_TABLE = "fact_runs"

LEGACY_FACT_RUNS = """\
CREATE TABLE IF NOT EXISTS fact_runs (
  id             INTEGER PRIMARY KEY,
  source_id      TEXT    NOT NULL REFERENCES records(id),
  source_hash    TEXT    NOT NULL,
  source_version INTEGER,
  rules          INTEGER NOT NULL,
  by             TEXT    NOT NULL CHECK (by IN ('script', 'model', 'whole')),
  status         TEXT    NOT NULL CHECK (status IN ('done', 'partial', 'failed')),
  model          TEXT    NOT NULL DEFAULT '',
  attempts       INTEGER NOT NULL DEFAULT 0,
  filled         INTEGER NOT NULL DEFAULT 0,
  sections       TEXT    NOT NULL DEFAULT '[]',
  error          TEXT    NOT NULL DEFAULT '',
  started_at     TEXT    NOT NULL,
  finished_at    TEXT,
  basis          TEXT    NOT NULL DEFAULT '',
  UNIQUE (source_id, source_hash, rules)
);
CREATE INDEX IF NOT EXISTS fact_runs_source ON fact_runs (source_id, status);
"""

# Narratives' three other tables whose column references `records(id)`. The
# fixture database does not hold them; a test that needs them creates them.
LEGACY_OTHER_REFERENCING_TABLES = """\
CREATE TABLE IF NOT EXISTS facts (
  id             INTEGER PRIMARY KEY,
  run_id         INTEGER NOT NULL REFERENCES fact_runs(id),
  source_id      TEXT    NOT NULL REFERENCES records(id),
  source_hash    TEXT    NOT NULL,
  source_version INTEGER,
  project_id     TEXT    NOT NULL DEFAULT '',
  section        INTEGER NOT NULL DEFAULT 0,
  seq            INTEGER NOT NULL,
  text           TEXT    NOT NULL,
  quote          TEXT    NOT NULL,
  field          TEXT    NOT NULL DEFAULT 'content',
  subject        TEXT    NOT NULL DEFAULT '',
  people         TEXT    NOT NULL DEFAULT '[]',
  projects       TEXT    NOT NULL DEFAULT '[]',
  fact_date      TEXT    NOT NULL DEFAULT '',
  date_from      TEXT    NOT NULL DEFAULT 'source' CHECK (date_from IN ('stated', 'source')),
  about_founder  INTEGER NOT NULL DEFAULT 0 CHECK (about_founder IN (0, 1)),
  how            TEXT    NOT NULL CHECK (how IN ('stated', 'filled', 'whole')),
  fact_hash      TEXT    NOT NULL,
  repeat_key     TEXT    NOT NULL DEFAULT '',
  UNIQUE (run_id, seq)
);
CREATE INDEX IF NOT EXISTS facts_source  ON facts (source_id, run_id);
CREATE INDEX IF NOT EXISTS facts_project ON facts (project_id);

CREATE TABLE IF NOT EXISTS fact_labels (
  source_id  TEXT    NOT NULL REFERENCES records(id),
  fact_hash  TEXT    NOT NULL,
  label      TEXT    NOT NULL CHECK (label IN ('people', 'projects', 'fact_date',
                                               'about_founder', 'field', 'reworded')),
  value      TEXT    NOT NULL,
  by         TEXT    NOT NULL CHECK (by IN ('script', 'sonnet', 'opus')),
  model      TEXT    NOT NULL DEFAULT '',
  rules      INTEGER NOT NULL DEFAULT 1,
  lookups    TEXT    NOT NULL DEFAULT '',
  made_at    TEXT    NOT NULL,
  PRIMARY KEY (source_id, fact_hash, label)
) WITHOUT ROWID;

CREATE TABLE IF NOT EXISTS label_calls (
  source_id   TEXT    NOT NULL REFERENCES records(id),
  section     INTEGER NOT NULL,
  text_hash   TEXT    NOT NULL,
  prompt_hash TEXT    NOT NULL,
  rules       INTEGER NOT NULL,
  doc_rules   INTEGER NOT NULL,
  lookups     TEXT    NOT NULL,
  status      TEXT    NOT NULL CHECK (status IN ('done', 'skipped', 'failed')),
  why         TEXT    NOT NULL DEFAULT '',
  attempts    INTEGER NOT NULL DEFAULT 0,
  model       TEXT    NOT NULL DEFAULT '',
  seconds     REAL    NOT NULL DEFAULT 0,
  chars       INTEGER NOT NULL DEFAULT 0,
  answer      TEXT    NOT NULL DEFAULT '{}',
  made_at     TEXT    NOT NULL,
  PRIMARY KEY (source_id, section)
) WITHOUT ROWID;
"""

# The fixture's records, by what each is there for.
LIVE_ID = "11111111-1111-4111-8111-111111111111"  # live, two versions
TOMBSTONED_ID = "22222222-2222-4222-8222-222222222222"  # tombstoned, one version
META_ID = "33333333-3333-4333-8333-333333333333"  # non-empty meta JSON
CRLF_ID = "44444444-4444-4444-8444-444444444444"  # CRLF line endings, multi-byte characters
NO_VERSION_ID = "55555555-5555-4555-8555-555555555555"  # no version row at all
DERIVED_ID = "66666666-6666-4666-8666-666666666666"  # derived from LIVE_ID, with a link

PROJECT_ID = "legacy-project"
REPO_UID = "repo-uid-1"

G1 = "2025-11-01T08:00:00+00:00"
G2 = "2025-11-02T09:30:00+00:00"
G3 = "2025-11-03T10:45:00+00:00"
TOMBSTONED_AT = "2025-11-04T12:00:00+00:00"

LIVE_FIRST_CONTENT = "# Plan\n\nfirst draft\n"
LIVE_CONTENT = "# Plan\n\nsecond draft\n"
TOMBSTONED_CONTENT = "a note that was removed\n"
META_CONTENT = "commit abc123: fix the parser\n"
META_JSON = '{"author": "Ada", "files": ["parser.py", "tests/test_parser.py"], "redactions": 2}'
# 37 characters and 47 UTF-8 bytes.
CRLF_CONTENT = "caf\u00e9 \u65e5\u672c\u8a9e\r\nsecond line \U0001f600\r\n  trailing  "
NO_VERSION_CONTENT = "a record whose version row was never written"
DERIVED_CONTENT = "A summary of the plan."

VERSION_META_JSON = '{"note": "as gathered"}'


def content_hash(content: str) -> str:
    """The SHA-256 hex of the content's UTF-8 bytes, as narratives writes it."""
    return hashlib.sha256(content.encode("utf-8")).hexdigest()


def _record(
    record_id: str,
    kind: str,
    ref: str,
    content: str,
    *,
    title: str = "",
    meta: str = "{}",
    layer: str = "raw",
    project_id: str = PROJECT_ID,
    scope: str = REPO_UID,
    occurred_at: str = "",
    changed_at: str = "",
    origin_uri: str = "",
    origin_rev: str = "",
    collector: str = "",
    gathered_at: str = G1,
    seen_at: str = G3,
    updated_at: str = G1,
    deleted_at: str = "",
) -> Dict[str, Any]:
    return {
        "id": record_id,
        "project_id": project_id,
        "layer": layer,
        "kind": kind,
        "ref": ref,
        "source_key": f"{scope}:{kind}:{ref}",
        "title": title,
        "content": content,
        "content_hash": content_hash(content),
        "size_bytes": len(content.encode("utf-8")),
        "meta": meta,
        "occurred_at": occurred_at,
        "changed_at": changed_at,
        "origin_uri": origin_uri,
        "origin_rev": origin_rev,
        "collector": collector,
        "gathered_at": gathered_at,
        "seen_at": seen_at,
        "updated_at": updated_at,
        "deleted_at": deleted_at,
    }


def _version(
    record_id: str,
    version: int,
    content: str,
    created_at: str,
    *,
    title: str = "",
    meta: str = "{}",
) -> Dict[str, Any]:
    return {
        "record_id": record_id,
        "version": version,
        "content": content,
        "content_hash": content_hash(content),
        "title": title,
        "meta": meta,
        "created_at": created_at,
    }


# Every `records` row the fixture holds, in the order it is inserted.
LEGACY_RECORDS: List[Dict[str, Any]] = [
    _record(
        LIVE_ID, "doc", "notes/plan.md", LIVE_CONTENT,
        title="Plan", occurred_at=G1, changed_at=G2, origin_uri="file:///repo/notes/plan.md",
        origin_rev="abc123", collector="docs", updated_at=G2,
    ),
    _record(
        TOMBSTONED_ID, "doc", "notes/removed.md", TOMBSTONED_CONTENT,
        title="Removed", collector="docs", updated_at=TOMBSTONED_AT, deleted_at=TOMBSTONED_AT,
    ),
    _record(
        META_ID, "commit", "abc123", META_CONTENT,
        title="fix the parser", meta=META_JSON, occurred_at=G2, collector="git",
        gathered_at=G2, updated_at=G2,
    ),
    _record(
        CRLF_ID, "memory", "notes/caf\u00e9.md", CRLF_CONTENT,
        title="Caf\u00e9 \u65e5\u672c\u8a9e", project_id="", scope="global", collector="memory",
    ),
    _record(NO_VERSION_ID, "doc", "notes/no-version.md", NO_VERSION_CONTENT, title="No version"),
    _record(
        DERIVED_ID, "summary", "notes/plan.md", DERIVED_CONTENT,
        title="Plan summary", layer="derived", collector="summarize", gathered_at=G3,
        updated_at=G3,
    ),
]

# Every `record_versions` row the fixture holds: two for the live record, none
# for NO_VERSION_ID, one for each of the others.
LEGACY_VERSIONS: List[Dict[str, Any]] = [
    _version(LIVE_ID, 1, LIVE_FIRST_CONTENT, G1, title="Plan", meta=VERSION_META_JSON),
    _version(LIVE_ID, 2, LIVE_CONTENT, G2, title="Plan"),
    _version(TOMBSTONED_ID, 1, TOMBSTONED_CONTENT, G1, title="Removed"),
    _version(META_ID, 1, META_CONTENT, G2, title="fix the parser", meta=META_JSON),
    _version(CRLF_ID, 1, CRLF_CONTENT, G1, title="Caf\u00e9 \u65e5\u672c\u8a9e"),
    _version(DERIVED_ID, 1, DERIVED_CONTENT, G3, title="Plan summary"),
]

# Every `record_links` row: the derived record rests on the live one's first content.
LEGACY_LINKS: List[Dict[str, Any]] = [
    {"derived_id": DERIVED_ID, "raw_id": LIVE_ID, "raw_hash": content_hash(LIVE_FIRST_CONTENT)},
]

# Every `fact_runs` row: one extraction of the live record's text.
LEGACY_FACT_RUN_ROWS: List[Dict[str, Any]] = [
    {
        "id": 1,
        "source_id": LIVE_ID,
        "source_hash": content_hash(LIVE_CONTENT),
        "source_version": 2,
        "rules": 3,
        "by": "script",
        "status": "done",
        "started_at": G3,
        "finished_at": G3,
    },
]

_ROWS = (
    ("records", LEGACY_RECORDS),
    ("record_versions", LEGACY_VERSIONS),
    ("record_links", LEGACY_LINKS),
    (REFERENCING_TABLE, LEGACY_FACT_RUN_ROWS),
)


def build_legacy_database(path: Union[str, Path]) -> Path:
    """Make a new database at ``path`` in narratives' shape; return the path.

    The file must not exist yet. It is built with the ``sqlite3`` module
    alone, the way narratives builds its own: ``executescript`` for the
    tables, no pragma but ``user_version``.
    """
    file = Path(path)
    if file.exists():
        raise FileExistsError(f"{file} is already there: the fixture builds a new database")
    conn = sqlite3.connect(str(file))
    try:
        conn.executescript(LEGACY_FACT_RUNS)
        conn.executescript(LEGACY_RECORD_TABLES)
        for table, rows in _ROWS:
            for row in rows:
                columns = ", ".join(row)
                marks = ", ".join("?" for _ in row)
                conn.execute(
                    f"INSERT INTO {table} ({columns}) VALUES ({marks})", tuple(row.values())
                )
        conn.execute(f"PRAGMA user_version = {NARRATIVES_USER_VERSION}")
        conn.commit()
    finally:
        conn.close()
    return file
