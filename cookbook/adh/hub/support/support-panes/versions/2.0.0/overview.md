
These are the panes of consented support access. A customer, or a hub user, sees who asked to look at their content, approves or refuses, ends a grant and reads the log of what was read. A product's admin asks for a grant, and once it is approved opens a read-only viewer. An operator, on one Customer Data Access page, sees every request, asks on a person's behalf, opens emergency access when it can't wait, and reads what was viewed under each. The data calls and the grant rules are in the support client ([adhsdk.ingredient.adh.hub.support.support-client](cookbook:059c2877-d705-4ff4-b649-554fdafcfaaa)); the step-up is the product admin session in the authentication client ([adhsdk.ingredient.data.services.auth.auth-client](cookbook:3ea9329e-5acc-4c43-b5ce-bb8c50570104)).

The pieces:

- `@adh-sdk/support-access` (`packages/web/packages/features/support-access/src/`, a new package): `SupportAccessPane` (customer and hub user), `GrantCard`, `AccessLogList`, `SupportGrantsPane` (product admin), `SupportViewer` and `AdminGrantCard` (the card of a grant for a product admin or an operator, reused by the operator panes).
- `@adh-sdk/adh-admin` (`packages/web/packages/features/adh-admin/src/panes/`): `CustomerDataAccessPane`, registered as the operator site's pane `customer-data`, with three tabs: Permission requests (`CustomerDataRequestsTab`), Emergency access (`CustomerDataEmergencyTab`) and Viewing history (`CustomerDataHistoryTab`).
- The hub's settings topic `support-access` (`topics.ts`, `registry.tsx` and `UserSettingsOverlay.tsx` in `packages/web/packages/adh/src/settings/`), which renders `SupportAccessPane side="account"` for the signed-in hub user and is hidden when the grants read answers 404.

