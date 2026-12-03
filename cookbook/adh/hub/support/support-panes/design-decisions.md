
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
