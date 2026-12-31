
Not applicable as a visual-state table. A record has two states, told apart by `deleted_at` alone:

| State | `deleted_at` | Reached by |
|-------|--------------|------------|
| Live | null | `upsert` (`inserted`, `revived`), `revive` |
| Tombstoned | the time it was tombstoned | `tombstone`, `tombstone_missing` |
