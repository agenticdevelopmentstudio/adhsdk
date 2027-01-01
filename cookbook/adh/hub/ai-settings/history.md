
| Version | Date | Author | Summary |
|---------|------|--------|---------|
| 1.1.1 | 2027-01-01 | Mike Fullerton | Compliance cites guideline rules in place of the retired compliance checks |
| 1.1.0 | 2026-12-03 | Mike Fullerton | Idle warmer: loadUserServices is exported, and warmAiSettings warms the services list under the hook's key; a failed warm read is not reported (loadUserServices takes a reporter, null from the warmer), vector ai-settings-037. |
| 1.0.4 | 2026-11-23 | Mike Fullerton | Overview: the connections and the Available switch are the user's, applying in every one of their workspaces, not one workspace's |
| 1.0.3 | 2026-11-23 | Mike Fullerton | Phase 8 review fixes: a failed Connect or Refresh request shows its message (refresh-models-failure settled), the editor reads its service from the prop, availability answers patch only their own model, errors are per model, unreadable model entries are dropped |
| 1.0.2 | 2026-11-23 | Mike Fullerton | Track availability changes per model: overlapping changes on different models each keep their own box disabled until their own request settles; vector ai-settings-031. |
| 1.0.1 | 2026-11-23 | Mike Fullerton | Phase 8 verify pass against the code: format.ts moved too, editor syncs liveService from its prop, a box is disabled only while its own request runs, ServicesSectionProps, ModelsTable.test.tsx vectors, Apple model item corrected |
| 1.0.0 | 2026-11-23 | Mike Fullerton | Initial creation: the AI Settings package for phase 8 |
