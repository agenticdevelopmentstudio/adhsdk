
The operator's AI processing panes in `@adh-sdk/adh-admin`: `AiNodesPane` (the hub's AI nodes, their
logs and settings) and the `WorkerTokens` section it mounts, over the admin-gated
client in `processing.ts` of `@adh-sdk/adh-admin-api` (`packages/web/packages/adh-admin-api/src/processing.ts`), which calls the legacy admin routes under `/api/processing/admin/...`; the public job routes under `/api/v1/processing/jobs` are the only `/api/v1` reads. This ingredient records the parts phase 9 (Jobs)
changes, written before that code:

- The worker token create form gains a **Pool** checkbox. A pool token also carries the
  `ai-processing:pool` scope, which lets a hub node claim AI steps of jobs ([adhsdk.ingredient.adh.hub.jobs](cookbook:0bcb370d-a44f-48a8-a313-0266c2f86e51)) from every
  product.
- `AiNodesPane` gains a **Dead jobs** section that lists the queue's dead rows, newest first, each with
  Retry.

The operator admin topics are unchanged. There is no operator "Jobs" topic today, so nothing is
relabelled.

