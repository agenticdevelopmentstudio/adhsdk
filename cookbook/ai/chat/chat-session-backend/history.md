
| Version | Date | Author | Summary |
|---------|------|--------|---------|
| 1.0.7 | 2027-01-01 | Mike Fullerton | Compliance cites guideline rules in place of the retired compliance checks |
| 1.0.6 | 2026-11-29 | Mike Fullerton | A closed or failed session fails every queued send and refuses later sends with messageFailed until a ready reopens it |
| 1.0.5 | 2026-11-29 | Mike Fullerton | Interrupt and a terminal state abandon a turn that never started: the in-flight send is failed and the wait for its turn cleared; a ready after a terminal state is honoured |
| 1.0.4 | 2026-11-29 | Mike Fullerton | verified against the code: state-ready and send fields, vector requirement columns, privacy, platform notes, compliance coverage |
| 1.0.3 | 2026-11-29 | Mike Fullerton | subscribe to the session in init; ignore a ready folded before the sent turn starts (review f7) |
| 1.0.2 | 2026-11-29 | Mike Fullerton | a failed turn marks the in-flight send, not a queued one; lastLocalID replaced by inFlightLocalID (review f4) |
| 1.0.1 | 2026-11-29 | Mike Fullerton | interrupt fails each dropped queued send and drops its id from unacknowledged (review f3) |
| 1.0.0 | 2026-11-29 | Mike Fullerton | Initial creation |
