---
id: 2eff6ca4-5479-44b3-8636-04e455009a10
title: "Support Panes"
type: ingredient
status: draft
language: en
summary: "Panes for consented support access: the customer's, the product admin's with a read-only viewer, and the operator's."
platforms:
  - typescript
  - web
tags:
  - support
  - panes
  - ui
depends-on:
  - 059c2877-d705-4ff4-b649-554fdafcfaaa
  - 3ea9329e-5acc-4c43-b5ce-bb8c50570104
version: 5.0.2
created: 2026-11-23
modified: 2027-01-01
author: Mike Fullerton
copyright: 2026 Mike Fullerton
license: MIT
related: []
references: []
---
# Support Panes

## Overview

These are the panes of consented support access. A customer, or a hub user, sees who asked to look at their content, approves or refuses, ends a grant and reads the log of what was read. A product's admin asks for a grant, and once it is approved opens a read-only viewer. An operator, on one Customer Data Access page, sees every request, asks on a person's behalf, opens emergency access when it can't wait, and reads what was viewed under each. The data calls and the grant rules are in the support client ([adhsdk.ingredient.adh.hub.support.support-client](cookbook:059c2877-d705-4ff4-b649-554fdafcfaaa)); the step-up is the product admin session in the authentication client ([adhsdk.ingredient.data.services.auth.auth-client](cookbook:3ea9329e-5acc-4c43-b5ce-bb8c50570104)).

The pieces:

- `@adh-sdk/support-access` (`packages/web/packages/features/support-access/src/`, a new package): `SupportAccessPane` (customer and hub user), `GrantCard`, `AccessLogList`, `SupportGrantsPane` (product admin), `SupportViewer` and `AdminGrantCard` (the card of a grant for a product admin or an operator, reused by the operator panes).
- `@adh-sdk/adh-admin` (`packages/web/packages/features/adh-admin/src/panes/`): the operator site's Customer Data Access section, `customer-data`, whose three parts its topic lists as `subtopics` for the admin rail, each a page: Permission requests (`CustomerDataRequestsPane`, drawing `CustomerDataRequestsTab`), Emergency access (`CustomerDataEmergencyPane`, `CustomerDataEmergencyTab`) and Viewing history (`CustomerDataHistoryPane`, `CustomerDataHistoryTab`). `CustomerDataAccessPane`, registered as the pane `customer-data`, is the bare section page and forwards a `?tab=` link from when the parts were tabs.
- The hub's settings topic `support-access` (`topics.ts`, `registry.tsx` and `UserSettingsOverlay.tsx` in `packages/web/packages/adh/src/settings/`), which renders `SupportAccessPane side="account"` for the signed-in hub user and is hidden when the grants read answers 404.

## Behavioral Requirements

### The person's pane

- **pane-grants**: `SupportAccessPane({ side })` MUST list the caller's grants, pending first, then live, then ended (newest request first within each); MUST show for each the grantee's name and role, the reason and the length asked for; MUST offer approve and deny on a pending grant, revoke on a live one, and nothing on an ended one, which is shown greyed with why it ended (Revoked, Denied, Lapsed or Expired). A grant with `consent` of `break_glass` MUST be marked "Emergency access" and say it was opened without asking.
- **pane-log**: under each approved grant the pane MUST show the read log (`AccessLogList`) grouped by table and day, as a sentence ("Ana from Support viewed your notes, 3 times on Tuesday"; "once" and "twice" for one and two, and "today" or "yesterday" for those days), never one line for each row read. It MUST page with `nextCursor` through a "Show more" button, regrouping over everything loaded.
- **pane-actions**: approve, deny and revoke MUST send the call of the client for the pane's `side` (`useDecideSupportGrant(side)`), and MUST leave the list and the log to refresh themselves by the invalidation the client's write hooks perform. A refusal MUST be shown as the backend words it.
- **pane-hidden-when-off**: when the grants read is refused with a 404 (applying `isSupportOff` to that read alone, so a refused viewer table is not mistaken for it), the pane MUST render nothing and the settings tab MUST be hidden.
- **settings-tab**: the hub's settings MUST list a "Support access" topic with the id `support-access` (in `topics.ts`), rendering `SupportAccessPane side="account"`, with its icon (a life buoy), description and the endpoint `/v1/account/support/grants` in `packages/web/packages/adh/src/settings/registry.tsx`. `useSettingsTopics` hides the topic when the account grants read answers 404, and shows it while that read is in flight or has failed any other way; `UserSettingsOverlay` takes its topics from it. A topic asked for while it is hidden (by `/settings/support-access`, or the overlay left on it when the read answers 404) MUST show the default topic instead of an empty pane; `visibleTopicId(topics, id, fallback?)` in `registry.tsx` is that rule (the fallback is the default topic unless the caller names another), and both `SettingsTab` and `UserSettingsOverlay` apply it. A host that narrows the sections with an allowlist (`UserSettingsSections({ sections })`, passed on as `useSettingsTopics({ only })`) that leaves out `support-access` MUST NOT make the account grants read at all (`useSupportGrants(null)`), and its fallback is the default topic when listed, else the first listed; with no allowlist, the read and the fallback are as above.

### The product admin's pane

- **request-form**: `SupportGrantsPane({ ecosystemId })` MUST offer a customer picker over the roster (`useProductCustomers`, narrowed by a search box), a reason of 10 to 500 characters (counted trimmed) and a length of 1 to 168 hours (7 days) as a whole number, default 24 hours, and MUST refuse, without a request, no customer chosen or a reason or length outside those bounds. A customer chosen and then filtered out of the list by the search counts as no customer chosen: the request only ever goes to a customer the picker shows.
- **step-up-redirect**: when the request, or a revoke, is refused as `step_up_required` (read from the error's code or its body), the pane MUST call `stepUp(returnPath)`, default `/support`, from the product admin session (or the `onStepUp` prop, which overrides it), and MUST NOT show the refusal as an error. With neither a session nor `onStepUp`, it MUST say to sign in again with the second factor. Opening a grant is not step-up gated; a refused viewer read is shown in place.
- **grant-list**: the pane MUST list the product's grants, live first, then pending, then ended, with each one's state, and MUST offer open and revoke on a live grant. While the grants read answers 404 the pane MUST say support access is not turned on for the product.
- **viewer-open**: a live grant MUST open `SupportViewer` (the Open button), which offers the tables of `SUPPORT_CONTENT_TABLES` in a picker, pages one table's rows with Previous and Next, and shows one row (read by its `id`; a table whose rows have no `id` shows in the table only). When the page's `hasMore` is true but its `nextCursor` is null (more rows, and no `id` on the last to page from), the viewer MUST say the table has more rows than it can page through, rather than end as if the table did.
- **viewer-read-only**: `SupportViewer` MUST render no control that edits, creates or deletes a row, and MUST show a row's fields as text (a cell cut at 80 characters; the row view shows the whole value). A table the backend refuses (404) is shown as unavailable, and a grant that has ended (403) as no longer live.

### The operator panes

- **operator-page**: the operator's panes MUST be one section, "Customer Data Access", whose three parts are its topic `subtopics` in `adminTopics.ts` (`CUSTOMER_DATA_SUBTOPICS`, alphabetical: Emergency access `emergency`, Permission requests `requests`, Viewing history `history`), each a page of its own under `/hub/customer-data/<id>` (the topic is in the Hub Configuration workspace), so the admin rail lists them as a topic list rather than tabs; the topic's `overviewHelp` says what the section is for while no part is chosen. Each part is its own pane, `CustomerDataRequestsPane`, `CustomerDataEmergencyPane` and `CustomerDataHistoryPane`, titled with the part's label and worded for someone who does not know the backend's terms (no "grant", "break glass" or "attestation" on screen). Each part MUST say what the section is for (`CUSTOMER_DATA_OVERVIEW`, the same words as the topic's `overviewHelp`) above its body, since a link or an old address lands straight on a part. `CustomerDataAccessPane`, the bare `/hub/customer-data`, MUST draw nothing; a `?tab=` link from when the parts were tabs never reaches it (see [pane-ids](#requirements/pane-ids)). A part's form with anything typed into it (Permission requests' ask, Emergency access) MUST ask before a navigation throws it away (`UnsavedChangesGuard`), since moving to another part unmounts it. View history on a request MUST open `/hub/customer-data/history?access=<id>`; the Viewing history pane MUST read the access from the router (`useSearchParams`, inside a Suspense boundary), so the first render after View history already shows that access, and write a pasted one there with `router.replace`, so a reload or a shared link shows the same history.
- **operator-grants**: the Permission requests part (`CustomerDataRequestsTab`) MUST list all grants (`/api/system/support-grants`, read through `useOperatorSupportGrants` of `@adh-sdk/adh-admin-api`) with a filter by status and by kind (the statuses in plain words: Waiting for an answer, Open, Declined, Never answered, Ran out, Ended early), emergency grants apart from those with permission, paged with Previous and Next; MUST offer a request on behalf of a target (a customer, with the product's ecosystem id, or a hub user; ids as uuids; reason and length as in [request-form](#requirements/request-form)) End access on a live grant, and View history on any grant that is not waiting for an answer; and MUST show a revoked emergency grant in red. A refused request is shown as the backend words it, and a `step_up_required` refusal as an instruction to sign in again with a second factor, since the operator console has no step-up redirect.
- **break-glass-form**: the Emergency access part (`CustomerDataEmergencyTab`) MUST ask for the target (a customer or a hub user, by uuid), the product for a customer, a reason of 10 to 500 characters (counted trimmed), an explanation of why it can't wait (the attestation) of at least 40 characters (counted trimmed), an incident or ticket reference of at most 500 characters and a length of 1 to 4 hours (default 1), MUST say that a second factor (aal 2, from a sign-in in the last ten minutes) is required, and MUST refuse a reason outside its bounds, a short attestation, a missing reference or a length outside the bounds without a request.
- **log-pane**: the Viewing history part (`CustomerDataHistoryTab`) MUST list the read log of one grant (`/api/system/support-access`, read through `useOperatorSupportAccess` of `@adh-sdk/adh-admin-api`), newest first, with each read's time, method and path, paged with Previous and Next. The backend reads it one grant at a time, so the part MUST take an access id (a grant's uuid), from View history or pasted, and read nothing before one is applied.
- **pane-ids**: the bare pane MUST be registered in `adminPanes.ts` and the topic in `adminTopics.ts` with the id `customer-data` (labeled "Customer Data Access", in the Hub Configuration workspace), and `index.ts` MUST export it and the three part panes; each part MUST have its pane in `CUSTOMER_DATA_PANES` (a `Record` over the part ids, so a part without a pane does not compile), and the admin site's pages test MUST find a page for every part. The admin site's old addresses `/support-grants`, `/break-glass` and `/support-access` MUST redirect permanently to `/hub/customer-data/requests`, `/hub/customer-data/emergency` and `/hub/customer-data/history`, and `/customer-data?tab=<part>` (`emergency`, `history`, `requests`) to `/hub/customer-data/<part>`, keeping the rest of the query (the `admin` entry's `extraRedirects` in the site registry, the last three matched with `has`), so an old link lands on its part before anything renders.

### The topic and the route

- **product-admin-topic**: `PRODUCT_ADMIN_TOPICS` MUST carry a `support` entry labeled "Support" with the `href` `/support` (in `features/product-admin/src/product-admin-topics.ts`), and MUST stay importable server-side.
- **route-share**: `/support` MUST be in the `hub` share (the hosted page) and in the `product-admin` share of `SITE_ROUTES_HUB` in `adh-registry/src/sites/routes.hub.generated.ts`.

## Appearance

Panes use the shared pane layout, card and list components. A grant is a card with the grantee's name and role, the reason, the length and a state badge: on the person's pane "Waiting for you", "Can view now" or why it ended (Revoked, Denied, Lapsed, Expired); on a product admin's or operator's, "Waiting for consent", "Live" or why it ended. A break-glass grant carries an extra badge ("Emergency access" everywhere), and a revoked one is red on the operator site; the operator list shows emergency grants apart from those with permission. The operator's three panes are tabs of one page under a short paragraph that says what the page is for. The log is a list of sentences under its grant. The viewer is a plain table with an Open button for each row that has an id and no edit actions.
## States

| State | Behaviour |
|---|---|
| Loading | A plain "Loading…" line in the list, the log and the viewer (for each page). |
| Empty | "No one has asked to see your content" on the person's pane; "No grants yet." for a product admin, "No grants." for an operator, "Nothing has been viewed yet." for a log, "No rows." for a table. |
| Error | The backend's message as error text ("Couldn't load support access: ..." on the person's pane), with no retry control. A 403 `step_up_required` is not an error on the product admin's pane. |
| Switch off | The person's pane renders nothing; its settings tab is hidden. A product admin's or operator's pane says support access is not turned on. |
| Pending, live, ended | The card's badge and the actions it offers. |

## Accessibility

Each action is a button with a name that includes the grantee ("Approve Ana's request"). A state is shown in words as well as colour. The log sentences are a list named for the grantee ("What Ana viewed"). The viewer's table has header cells and each row's Open button is named for its row ("Open row 12"), so the row view is reachable by keyboard.

## Conformance Test Vectors

Vectors are asserted in `src/__tests__/SupportAccessPane.test.tsx` and `SupportGrantsPane.test.tsx` under `features/support-access`, and in `customerDataAccessPane.test.tsx`, `customerDataRequestsTab.test.tsx`, `customerDataEmergencyTab.test.tsx` and `customerDataHistoryTab.test.tsx` under `features/adh-admin/src/__tests__/`.

| ID | Requirements | Input | Expected |
|----|-------------|-------|----------|
| support-panes-001 | pane-grants | One pending, one live and one ended grant | Pending first; approve and deny on the first, revoke on the second, no action on the third |
| support-panes-002 | pane-actions | Approve pressed on `side="account"` | The decision is called with the grant's id and `approve`; the client POSTs `/v1/account/support/grants/{id}/approve` |
| support-panes-003 | pane-log | Three reads of notes on one day | One sentence naming the table and "3 times" ("Ben from Support viewed your notes, 3 times today") |
| support-panes-004 | pane-hidden-when-off | The grants read answered 404 | The pane renders nothing |
| support-panes-005 | request-form | A reason of nine characters; a length of 192 hours (eight days) | No request is sent; the form shows the message |
| support-panes-006 | step-up-redirect | The request refused as `step_up_required` | `stepUp('/support')` is called and no error is shown (also when read from the refusal's body; `onStepUp` overrides it) |
| support-panes-007 | viewer-read-only | A live grant opened to a table | The rows are shown and no edit, create or delete control exists (only Open, Previous and Next) |
| support-panes-008 | operator-grants | A revoked break-glass grant | The row is red |
| support-panes-009 | break-glass-form | An attestation of 39 characters | No request is sent |
| support-panes-010 | product-admin-topic, route-share | The topic list and the route share | A `support` entry with `/support`; the `/support` line in each share |
| support-panes-011 | settings-tab | The hub settings registry | A `support-access` topic with its endpoint `/v1/account/support/grants`, hidden on a 404 |
| support-panes-012 | grant-list | A product with one live and one ended grant | Both listed with their states, live first; open and revoke only on the live one |
| support-panes-013 | viewer-open | A live grant opened | The tables of `SUPPORT_CONTENT_TABLES` are offered; one table pages its rows (Next, Previous) and one row opens |
| support-panes-014 | log-pane, pane-ids | The log pane with a grant id applied, and with none; the registries | Only that grant's reads, newest first, and nothing read before an id is applied; the `customer-data` id present in `adminPanes.ts` and `adminTopics.ts` with its three parts, alphabetical, and its overview, and every pane exported |
| support-panes-015 | break-glass-form | The form open | It says a second factor is required, and refuses a missing reference |
| support-panes-016 | operator-page | The bare pane; each part pane; a part's form with text typed in, then a navigation; View history on an ended request; Viewing history at `?access=<id>`, then a pasted id, then another address | The bare pane draws nothing; each part is titled with its label, says what the section is for and fetches only its own data; the form asks before the navigation and keeps its text on Stay; View history pushes `/hub/customer-data/history?access=<id>`; Viewing history shows the access the router's address names, replaces the address with a pasted one and follows the router to another |
| support-panes-017 | pane-ids | `/customer-data?tab=requests`, `?tab=emergency`, `?tab=history&access=<id>`; a part id with no pane or page | Each redirects permanently to `/hub/customer-data/<part>` before anything renders, `access` kept; a part with no pane fails to compile, and one with no page fails the admin site's pages test |
## Edge Cases

- **A lapsed request (MUST)**: a request undecided for seven days shows as ended ("Lapsed"), with no approve button.
- **A grant ending while open (MUST)**: when a viewer read is refused because the grant has ended (403), the viewer says "This grant is no longer live." and offers no next page.
- **Break-glass on a person who is also a customer (MUST)**: the grant keeps the break-glass mark (it follows the grant's `consent`) in every list that shows it.
- **No second factor (MUST)**: a product admin without one is sent by the backend's refusal through the step-up redirect (`/auth/signin` with `prompt=login` and `max_age=600`); what the sign-in does after that, including enrolment, is the sign-in's, not the pane's.

## Configuration

| Option | Type | Default | Description |
|--------|------|---------|-------------|
| `side` | `"customer"` or `"account"` | none, required | Which routes `SupportAccessPane` calls. |
| `ecosystemId` | string | none, required | The product `SupportGrantsPane` asks for grants in. |
| `returnPath` | string | `/support` | Where `SupportGrantsPane`'s step-up sign-in comes back to. |
| `onStepUp` | function | the product admin session's `stepUp` | Overrides the step-up of `SupportGrantsPane`. |
| `help` | node | none | Help content for each operator pane's title. |
| Length | hours | 24 (1 for break-glass) | Default request length; whole hours, bounds 1 to 168 (consented), 1 to 4 (break-glass). |
| Reason | characters | none | 10 to 500. |
| Attestation | characters | none | At least 40, counted trimmed. |
| Reference | characters | none | Required for break-glass; at most 500. |

## Deep Linking

The product admin's Support topic opens at `/support`, and the step-up returns the person there. The hosted page for an emailed link is a website page, not part of this component.

## Localization

The strings (headings, button names, state badges, the log sentences with their counts and days) are English literals in the components; none goes through a localization layer yet. The read count has its own words ("once", "twice", "N times") and the day is named as a person says it ("today", "yesterday", the weekday, then the date), using the browser's locale only for a grant's time. A port MUST localize every string and use plural forms for the read count.
## Accessibility Options

The panes follow the shared reduced-motion and contrast settings; nothing here animates.

## Feature Flags

Not applicable: the panes read no flag. The backend's `support-consented-access` switch is seen as a 404, which hides the person's pane and tab.

## Analytics

Not applicable: the panes emit no event.

## Privacy

- **Data collected**: None by the panes. They show a customer's rows only to a product admin holding a live grant, and only in the viewer.
- **Storage**: None. The viewer's rows live in React Query's memory cache and MUST NOT be written to storage or the URL.
- **Transmission**: Through the support client only.
- **Retention**: None.

## Logging

Not applicable: the panes log nothing.

## Platform Notes

- **SwiftUI**: Port each pane as a view over the same client, keeping the viewer free of edit controls.
- **Compose**: Use screens over the same repository and a read-only table.
- **React/Web**: The source platform: `packages/web/packages/features/support-access/` (a workspace package named `@adh-sdk/support-access`) and `packages/web/packages/features/adh-admin/src/panes/`. The `adh` package's `dist/` is rebuilt and committed after a change to its settings.
- **AppKit / UIKit**: As SwiftUI.
- **WinUI 3**: A page for each pane over the same client.

## Reference Implementations

| Platform | Location | Conformance |
|----------|----------|-------------|
| web | `packages/web/packages/features/support-access/` | confirmed (5.0.1) |
| web | `packages/web/packages/features/adh-admin/src/panes/supportTarget.tsx` | confirmed (5.0.1) |
| web | `packages/web/packages/adh/src/settings/registry.tsx` | confirmed (5.0.1) |
| web | `packages/web/packages/adh/src/settings/topics.ts` | confirmed (5.0.1) |
| web | `packages/web/packages/features/adh-admin/src/panes/CustomerDataAccessPane.tsx` | confirmed (5.0.1) |
| web | `packages/web/packages/features/adh-admin/src/panes/CustomerDataRequestsTab.tsx` | confirmed (5.0.1) |
| web | `packages/web/packages/features/adh-admin/src/panes/CustomerDataEmergencyTab.tsx` | confirmed (5.0.1) |
| web | `packages/web/packages/features/adh-admin/src/panes/CustomerDataHistoryTab.tsx` | confirmed (5.0.1) |

## Design Decisions

**Decision**: The customer's pane is one component for customers and hub users, chosen by `side`.
**Rationale**: The two views use the same routes under different prefixes, so one pane and one set of tests serve both.
**Approved**: pending

**Decision**: The viewer shows rows as text and has no edit controls at all.
**Rationale**: A grant is read-only in the design; a control that could never succeed would only mislead.
**Approved**: pending

**Decision**: The product admin pane starts the step-up (through the session's `stepUp` or an `onStepUp` prop) and the data client only recognises it (`isStepUpRequired`).
**Rationale**: Navigation belongs to the session provider; the pane decides where to return to.
**Approved**: pending

**Decision**: The strings are English literals in the components for now, with no localization layer.
**Rationale**: No hub pane is localized yet, so these follow the rest; the debt is paid when the hub adopts a localization layer, and **Localization** says what a port must do meanwhile.
**Approved**: pending


**Decision**: The operator console's Customer Data Access parts are a topic list in the admin rail, each its own page, not tabs.
**Rationale**: The owner asked for the hub's design language (2026-12-03): the hub chooses between pages with a topic list, and these were the only tabs in the admin console. The parts are data on the topic (`subtopics`), so the site's rail draws them with nothing specific to this section.
**Approved**: 2026-12-03
## Compliance

| Check | Status | Category |
|-------|--------|----------|
| should-separate-ui-logic-and-data ([adc.principle.separation-of-concerns](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/1357be12-5a58-4143-a570-849c114770c5)) | partial | best-practices |
| must-unit-test-business-logic ([adc.guideline.implementing.testing.testing](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/42220186-4305-45cd-8e7d-a8d1172b6fbd)) | partial | best-practices |

The code is written. The panes hold no data rules (those are in the support client), and each pane has tests beside it. Both checks stay partial: no coverage figure has been measured, and the ingredient has not been confirmed check by check against the code.

## Change History

| Version | Date | Author | Summary |
|---------|------|--------|---------|
| 5.0.2 | 2027-01-01 | Mike Fullerton | Compliance cites guideline rules in place of the retired compliance checks |
| 5.0.1 | 2026-12-06 | Mike Fullerton | Operator grant and log routes are the legacy /api/system/support-grants and /api/system/support-access, read through @adh-sdk/adh-admin-api |
| 5.0.0 | 2026-12-06 | Mike Fullerton | The settings-tab requirement covers the sections allowlist: a list without Support access makes no account grants read, and its fallback is the first listed topic when the default is not listed. |
| 4.0.0 | 2026-12-05 | Mike Fullerton | The admin site's old addresses and ?tab= links redirect to the parts' addresses under the Hub Configuration workspace, /hub/customer-data/<part>. |
| 3.0.1 | 2026-12-04 | Mike Fullerton | Feature flag keys renamed to <general>-<specific> (backend migration 0346) |
| 3.0.0 | 2026-12-03 | Mike Fullerton | The operator's Customer Data Access parts are a topic list (subtopics) of their own pages instead of tabs; ?tab= links are forwarded. Each part says what the section is for; its forms ask before a navigation throws away typed text; Viewing history reads ?access= from the router; ?tab= links redirect on the server. |
| 2.0.0 | 2026-12-02 | Mike Fullerton | The operator's three panes are one Customer Data Access page with three tabs, in plain words; the old routes redirect |
| 1.1.0 | 2026-11-23 | Mike Fullerton | Matches the code: operator filters and log pane, customer search, step-up on request and revoke, viewer paging, settings tab, break-glass bounds, English-literals decision |
| 1.0.0 | | | Initial creation |
