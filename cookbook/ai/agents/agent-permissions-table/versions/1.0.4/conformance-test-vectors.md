Vectors are derived from the design (section 3) and mockup 2. Logic vectors test `AgentPermissionGroup` directly; the rest drive the view. Each is a test in `AgentPermissionGroupTests.swift`, named by its number.

| ID | Requirements | Input | Expected |
|----|-------------|-------|----------|
| agent-permissions-table-001 | resolve-reported-only | Groups `Read notices` (`list_notices`, `get_notice`, `notice_stats`), `Answer notices for you` (`respond_to_notice`); reported tools `list_notices`, `notice_stats` | One group, `Read notices`, with `list_notices`, `notice_stats`; the other is hidden |
| agent-permissions-table-002 | resolve-other | Reported tool `custom_tool` in no group | A last group `Other` holding `custom_tool` |
| agent-permissions-table-003 | resolve-duplicates | `hide` named by two groups | It appears in the first only |
| agent-permissions-table-004 | resolve-undo-only | Group names `restore_notices`; the daemon does not report it | It is absent |
| agent-permissions-table-005 | cell-uniform | Three tools, all `auto` in set `notifications` | Cell title `Allow` |
| agent-permissions-table-006 | cell-mixed | Tools `auto`, `ask`, `auto` in `external` | Cell title `Mixed`, a disabled selected first item |
| agent-permissions-table-007 | cell-items, cell-default-label | A group whose tools all default to `auto` | Items `Allow`, `Ask`, `Never`, separator, `Use default (Allow)` |
| agent-permissions-table-008 | cell-default-label | Tools defaulting to `auto` and `ask` | `Use each tool's default` |
| agent-permissions-table-009 | cell-choose | Choose `Never` in the `external` cell of `Change global rules` (three tools) | `onChange("external", [three tools], .never)` once; no request made |
| agent-permissions-table-010 | cell-choose | Choose `Use default` | `onChange(set, tools, nil)` |
| agent-permissions-table-011 | cell-missing-set | A set's permissions omit one tool | That tool counts as its default permission |
| agent-permissions-table-012 | update | Choose `Never`, then call `update` with permissions unchanged | The cell shows what the update says, not the user's pending choice |
| agent-permissions-table-013 | enabled | `isEnabled = false` | Every popup is disabled and the rows are dimmed |
| agent-permissions-table-014 | row-title, column-heading | The mockup's groups | Headings `What it may do`, `Agent`, `External (MCP)`; row `Read notices` with its tool names in a second line |
| agent-permissions-table-015 | row-wrap-width | The table in a window, laid out at a narrow and then a wide width | Layout settles at each width without raising; the tool names' wrapping width is within a point of their column width |
| agent-permissions-table-016 | column-align | The mockup's groups in a window | Each set's popups share one leading x in every row; the last column ends at the trailing inset |
