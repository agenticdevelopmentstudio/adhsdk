
| Version | Date | Author | Summary |
|---------|------|--------|---------|
| 1.7.1 | 2027-01-01 | Mike Fullerton | Compliance cites guideline rules in place of the retired compliance checks |
| 1.7.0 | 2026-12-06 | Claude Sonnet 5.5 | Phase 4: arrivalModel, thinking inheritance (nil, 0, N), defaultAgent(_:), activityFeed(), activity event call_id/actor/undoable, refused asks recorded (agent-host-066 to 077) |
| 1.6.0 | 2026-12-06 | Mike Fullerton | Phase 2: per-tool permission gate (auto/ask/never, the external set), approvals broker and events, activity log and undo hooks, triggers hooks, agents-v2 migration |
| 1.5.0 | 2026-12-06 | Mike Fullerton | A merged envelope carries first_seq, so seq stays gapless for gap-checking clients |
| 1.4.0 | 2026-12-06 | Mike Fullerton | send refuses empty or whitespace-only text with emptyMessage |
| 1.3.0 | 2026-12-06 | Mike Fullerton | A tool error thrown because of cancellation counts as cancellation; AgentStore.append refuses a deleted session |
| 1.2.0 | 2026-12-06 | Mike Fullerton | Add context-answers-unanswered-calls: a tool call left unanswered by an interrupt is answered with an interrupted error result in the next context (agent-host-047) |
| 1.1.0 | 2026-11-25 | Mike Fullerton | Add envelope-merge: AgentEnvelope.merging folds a session's consecutive text or thinking deltas (agent-host-045, 046) |
| 1.0.0 | 2026-11-25 | Mike Fullerton | Initial creation |
