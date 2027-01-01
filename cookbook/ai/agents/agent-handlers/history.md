
| Version | Date | Author | Summary |
|---------|------|--------|---------|
| 1.4.1 | 2027-01-01 | Mike Fullerton | Compliance cites guideline rules in place of the retired compliance checks |
| 1.4.0 | 2026-12-06 | Claude Sonnet 5.5 | Phase 4: GET agents/<id>/default (404 no_default), GET activity/stream (SSE recorded/undone, 400 use_activity_channel over XPC), arrival_model on the wire (agent-handlers-067 to 076); GET models/<id>/status (models-status) |
| 1.3.0 | 2026-12-06 | Mike Fullerton | Phase 2: permissions, approvals, activity and undo routes; POST tools gated with the external set (403/408); RemoteAgentTools waits 180 s |
| 1.2.0 | 2026-12-06 | Mike Fullerton | emptyMessage maps to 400 bad_request |
| 1.1.0 | 2026-11-25 | Mike Fullerton | POST models calls the registry's atomic create (duplicate maps to 409); the decoding-error description is the shared HandlerError.describe. |
| 1.0.0 | 2026-11-25 | Mike Fullerton | Initial creation |
