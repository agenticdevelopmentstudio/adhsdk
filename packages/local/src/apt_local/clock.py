"""The clock: the current time as an ISO-8601 UTC string."""
from __future__ import annotations

from datetime import datetime, timezone


def utc_now() -> str:
    """The current time in UTC, as ``datetime.isoformat`` writes it.

    The string always ends ``+00:00``, and ``datetime.fromisoformat`` reads it
    back. Every function here that records a time takes it from the caller
    when the caller gives one, and from this clock otherwise.
    """
    return datetime.now(timezone.utc).isoformat()
