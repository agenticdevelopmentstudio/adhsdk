---
id: d3ba2e4e-bfce-4876-a05b-4ad7db88b34d
title: "Processing Admin"
type: ingredient
version: 1.0.5
status: draft
language: en
created: 2026-11-23
modified: 2027-01-01
author: Mike Fullerton
copyright: 2026 Mike Fullerton
license: MIT
summary: "The operator's AI processing panes: worker tokens with the Pool checkbox, and the dead jobs list with Retry in AiNodesPane."
platforms:
  - typescript
  - web
tags:
  - hub
  - admin
  - processing
  - jobs
depends-on: []
related:
  - 0bcb370d-a44f-48a8-a313-0266c2f86e51
references: []
approved-by: ""
approved-date: ""
---

# Processing Admin

## Overview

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

## Behavioral Requirements

### Worker tokens

- **worker-token-name-required**: The create dialog MUST ask for a name, and MUST NOT submit a name that is
  blank after trimming.
- **worker-token-pool-checkbox**: The create dialog MUST offer a "Pool" checkbox, unchecked by default,
  whose description says that a pool token can claim AI steps of jobs from every product. The create
  MUST send `{ name, pool }`, with `pool` true only when the box is checked.
- **worker-token-scope-shown**: The tokens list MUST show whether each token is a pool token ("Pool" or
  "Worker"), read from the token's `pool` boolean, which the backend sets when the token carries
  `ai-processing:pool`.
- **worker-token-reveal-once**: The created token MUST be shown once in a read-only field with a copy
  button, and closing the reveal MUST ask "Close without copying?" first. That confirm's buttons MUST read
  "Close without copying" and "Keep open", so the button that drops the token is named for what it does
  and no other "Close" on the page shares its name.
- **worker-token-revoke-confirm**: Revoke MUST ask for confirmation and MUST say that every node using the
  token stops working.

### Dead jobs

- **dead-jobs-section**: `AiNodesPane` MUST show a "Dead jobs" section listing the queue's dead rows through
  `listDeadJobs`, which reads `GET /api/v1/processing/jobs?status=dead`, newest first. Each row shows
  its type, its ecosystem, its attempts, its last error and when it died.
- **dead-jobs-retry**: Each dead row MUST offer Retry, which calls `retryDeadJob(id)` (`POST
  /api/processing/jobs/:id/retry`, a legacy admin route) and removes the row from the list once the call succeeds.
- **dead-jobs-retry-failure-shown**: A failed retry MUST be shown beside the list, and the row MUST stay.
- **dead-jobs-empty**: With no dead rows the section MUST say "No dead jobs."

### Topics

- **admin-topics-unchanged**: The operator admin topics MUST stay as they are. No "Jobs" or "Queue" topic
  is added, and none is renamed.

## Appearance

- **Layout**: The Dead jobs section sits in `AiNodesPane` below the worker tokens, as an editable list
  with the same columns, sorting and search as the other processing lists.
- **Checkbox**: The Pool checkbox sits under the Name field in the create dialog, with its description in
  the muted text token.
- **Error text**: The last error is shown cut to one line, with the whole error in its title.

## States
| State | Appearance change |
|-------|------------------|
| Loading | The dead jobs list shows the shared list's loading state. |
| Read failed | The list shows "Couldn't load dead jobs" with the error. |
| Empty | The list says "No dead jobs." |
| Retrying | The row's Retry is disabled until the call returns. |
| Retry failed | The error shows beside the list and the row stays. |
| Pool checked | The create sends `pool: true`; the created token is listed as a pool token. |

## Accessibility

- **Role/trait**: The Dead jobs section is a `section` labelled "Dead jobs". The Pool control is a native
  checkbox.
- **pool-checkbox-label**: The Pool checkbox MUST have the accessible name "Pool".
- **retry-label**: Each row's Retry button MUST name the row, for example `aria-label="Retry <type>
  <id>"`, so one row's button can be told from the next.
- **Keyboard**: Every control is a native input, checkbox or button.

## Conformance Test Vectors

The Pool checkbox, the Dead jobs section and the two client calls are written. These vectors are the
tests the package carries for them, in `src/processing/processingAdmin.test.tsx`.

| ID | Requirements | Input | Expected |
|----|-------------|-------|----------|
| processing-admin-001 | worker-token-pool-checkbox | Open the create dialog | The Pool checkbox is present and unchecked. |
| processing-admin-002 | worker-token-pool-checkbox | Create a token named `edge-1` with Pool checked | The create call's body is `{ name: "edge-1", pool: true }`. |
| processing-admin-003 | worker-token-pool-checkbox, worker-token-name-required | Create a token named `  edge-2 ` with Pool unchecked | The create call's body is `{ name: "edge-2", pool: false }`. |
| processing-admin-004 | dead-jobs-section | Two dead rows, the newer second in the response | Both are listed with the newer first. |
| processing-admin-005 | dead-jobs-retry | Retry a dead row; the call succeeds | `retryDeadJob` is called with the row's id and the row leaves the list. |
| processing-admin-006 | dead-jobs-retry-failure-shown | Retry a dead row; the call answers 409 | The error is shown and the row stays. |
| processing-admin-007 | dead-jobs-empty | No dead rows | The section says "No dead jobs." |
| processing-admin-008 | admin-topics-unchanged | The operator admin topics | No topic is labelled "Jobs" or "Queue". |

## Edge Cases

- **Null and empty input**: No dead rows shows "No dead jobs." (MUST). A dead row with no last error shows
  an em dash (MUST).
- **Concurrent access**: A row retried by another operator first answers with an error, which is shown,
  and the row leaves the list on the next read (MUST).
- **Old tokens**: Tokens minted before phase 9 carry only `ai-processing:worker` and are listed as not
  pool tokens (MUST).

## Configuration
| Option | Type | Default | Description |
|--------|------|---------|-------------|
| `help` (AiNodesPane) | `ReactNode` | omitted | Help shown beside the pane title, as today. |
| `pool` (create input) | boolean | `false` | Whether the minted worker token also carries `ai-processing:pool`. |

## Deep Linking

Not applicable: the panes are mounted by the operator admin site, which owns the URL; the Dead jobs
section is part of the AI Nodes page and has no route of its own.

## Localization
| String Key | Default (en) | Context |
|-----------|-------------|---------|
| n/a (literal) | Pool | Create dialog checkbox |
| n/a (literal) | Dead jobs | Section heading |
| n/a (literal) | No dead jobs. | Empty list |
| n/a (literal) | Couldn't load dead jobs | Read failure |
| n/a (literal) | Retry | Row action |

## Accessibility Options

- **Reduce Motion**: Not applicable: nothing animates.
- **Increase Contrast**: All colors are theme tokens.
- **Differentiate Without Color**: Pool tokens and dead rows are shown by text, not color.

## Feature Flags

Not gated by a flag in this package. The operator routes are admin-gated by the backend. Dead rows of
jobs steps exist only once the `jobs-feature` switch lets runs start.

## Analytics

Not applicable: the panes make no analytics or telemetry calls.

## Privacy

- **Data collected**: None new. A dead row shows its type, ecosystem, attempts and last error. It does not
  show the row's payload, which can hold a customer's prompt.
- **Storage**: The worker token is stored by the backend only as a hash and is shown once.
- **Pool tokens**: A pool token's node sees prompts from every product, so the checkbox's description
  says so and operators should mint pool tokens only for hub nodes.

## Logging

Not applicable: the panes contain no logging calls. Failures are shown in the shared error text.

## Platform Notes

- **SwiftUI**: A `Toggle("Pool", isOn:)` in the create `Form`, and a `List` of dead rows with a trailing
  "Retry" `Button` per row; disable it while its task runs.
- **Compose**: A `Checkbox` with a `Text` label in a `Row` with `Modifier.toggleable`, and a `LazyColumn` of dead
  rows each with a `TextButton("Retry")`.
- **React/Web**: The source platform. The checkbox is a native input in the shared create dialog, the
  list is the shared editable list, and the two calls are `authedJson` functions in `processing.ts` of `@adh-sdk/adh-admin-api`
  with react-query hooks beside the others.
- **AppKit / UIKit**: An `NSButton` checkbox (or `UISwitch`) in the sheet, and an `NSTableView` or
  `UITableView` of dead rows with a Retry button cell.
- **WinUI 3**: A `CheckBox` in the `ContentDialog`, and a `ListView` of dead rows with a Retry
  `Button` in each item template.

## Reference Implementations

| Platform | Location | Conformance |
|----------|----------|-------------|
| web | `packages/web/packages/features/adh-admin/src/processing/WorkerTokens.tsx` | confirmed (1.0.4) |
| web | `packages/web/packages/features/adh-admin/src/processing/DeadJobs.tsx` | confirmed (1.0.4) |
| web | `packages/web/packages/features/adh-admin/src/panes/AiNodesPane.tsx` | confirmed (1.0.4) |
| web | `packages/web/packages/adh-admin-api/src/processing.ts` | confirmed (1.0.4) |

## Design Decisions

**Decision**: Dead jobs go in a section of `AiNodesPane`, not a new topic.
**Rationale**: Per the phase 9 design, there was no dead job list to add Retry to and no "Jobs" topic to
relabel, and the topics stay unchanged.
**Approved**: pending

**Decision**: The Pool scope is a checkbox on the existing worker token mint.
**Rationale**: Per the design (call C9), a pool token is a worker token with one more scope, so it reuses
the mint, the reveal and the revoke.
**Approved**: pending

**Decision**: A dead row shows no payload.
**Rationale**: A step's payload can hold a customer's prompt, and the operator needs only the type,
error and attempts to decide to retry.
**Approved**: pending

## Compliance

| Check | Status | Category |
|-------|--------|----------|
| should-separate-ui-logic-and-data ([adc.principle.separation-of-concerns](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/1357be12-5a58-4143-a570-849c114770c5)) | passed | Best Practices |
| must-unit-test-business-logic ([adc.guideline.implementing.testing.testing](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/42220186-4305-45cd-8e7d-a8d1172b6fbd)) | partial | Best Practices |
| must-handle-documented-error-codes ([adc.guideline.implementing.networking.error-responses](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/631b7b61-985a-4f5d-9c44-2cfbfdb9091b)) | passed | Access Patterns |
| must-use-platform-secure-storage ([adc.guideline.implementing.security.secure-storage](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/926dff1a-dc12-46a4-b8c1-bdedbc142afd)) | passed | Security |
| should-follow-wai-aria-authoring-practices ([adc.guideline.implementing.accessibility.accessibility](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/3d970d6a-2d71-48f3-9f84-69c1d823d6e8)) | passed | Accessibility |

Each check was read against the phase 9 code:
- `should-separate-ui-logic-and-data`: the calls and their query hooks sit in `processing.ts` of `@adh-sdk/adh-admin-api`; `WorkerTokens.tsx`
  and `DeadJobs.tsx` only render.
- `must-unit-test-business-logic`: `partial`. `processingAdmin.test.tsx` carries vectors 001 to 008, written in
  phase 9 without being run, so they are not yet known to pass.
- `must-handle-documented-error-codes`: a failed dead-jobs read and a failed retry are both shown, and the row stays.
- `must-use-platform-secure-storage`: a minted token is shown once in the reveal and never written to storage.
- `should-follow-wai-aria-authoring-practices`: the Pool checkbox has the accessible name "Pool" and a described-by description.
## Change History
| Version | Date | Author | Summary |
|---------|------|--------|---------|
| 1.0.5 | 2027-01-01 | Mike Fullerton | Compliance cites guideline rules in place of the retired compliance checks |
| 1.0.4 | 2026-12-06 | Mike Fullerton | Client moved to @adh-sdk/adh-admin-api (src/processing.ts); admin calls are /api/processing/admin legacy routes, the dead-jobs list stays on the public /api/v1/processing/jobs |
| 1.0.3 | 2026-12-04 | Mike Fullerton | Feature flag keys renamed to <general>-<specific> (backend migration 0346) |
| 1.0.2 | 2026-11-24 | Mike Fullerton | worker-token-reveal-once names the drop confirm's buttons: "Close without copying" and "Keep open" |
| 1.0.1 | 2026-11-23 | Mike Fullerton | Code written: the pool flag is read from the token's pool boolean; vectors and compliance read against the code |
| 1.0.0 | 2026-11-23 | Mike Fullerton | Initial creation: the Pool checkbox and the Dead jobs section for phase 9, written before the code |
