| State | Meaning |
|-------|---------|
| Loading | `events()` has been called and `transcriptLoaded` has not been emitted |
| Ready | The transcript is loaded and no turn is in flight; `stateChanged(.ready)` |
| Responding | A turn is in flight, from a send or from the first live event of another client's turn; `stateChanged(.responding)` |
| Closed | `close()` was called; the stream has finished |

An activity row moves running, then done or undoable, then undone; it can end failed. An approval card moves pending, then approved, denied or expired. A thinking row moves from streaming to finished.
