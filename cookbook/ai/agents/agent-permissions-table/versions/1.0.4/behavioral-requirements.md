### Inputs and callback

- **sets**: The view MUST be created with an ordered list of permission sets, each an id (an agent id or `external`) and a column title, for example `notifications` as `Agent` and `external` as `External (MCP)`.
- **groups**: The view MUST be created with an ordered list of `AgentPermissionGroup` values, each a title and an ordered list of tool names.
- **update**: The view MUST expose `update(tools:permissions:)`, taking the tool infos the daemon reports and, for each set id, its `[ToolPermissionInfo]`, and MUST redraw from them alone, replacing any state the user changed in a popup that was not confirmed by a later update.
- **callback**: The view MUST report a choice through `onChange: (setId: String, tools: [String], permission: ToolPermission?) -> Void`, with every tool of the group and `nil` for "Use default"; it MUST make no request itself.
- **enabled**: `isEnabled` false MUST disable every popup and MUST dim the rows without hiding them.

### Group resolution

- **resolve-reported-only**: A group MUST list only the tools the daemon reports, in the group's own order, and a group left with none MUST be hidden.
- **resolve-other**: A reported tool that is in no group MUST go into one last group titled `Other`, in the order reported, shown only when it has a tool.
- **resolve-duplicates**: A tool named by more than one group MUST appear in the first group that names it only.
- **resolve-empty**: With no reported tools the view MUST show no group rows.
- **resolve-undo-only**: A tool the daemon does not report (an undo-only tool such as `restore_notices`) MUST NOT appear, even when a group names it.

### Cells

- **cell-uniform**: A cell whose tools all have the same effective permission in the set MUST show that permission as its title: `Allow` for `auto`, `Ask` for `ask`, `Never` for `never`.
- **cell-mixed**: A cell whose tools differ MUST show the title `Mixed`, as an extra first item that is disabled and selected, present only while the cell is mixed.
- **cell-missing-set**: A set with no information for a tool (the set's permissions did not list it) MUST count that tool as its default permission.
- **cell-items**: A cell's popup MUST offer `Allow`, `Ask`, `Never`, a separator, and `Use default (<default>)`.
- **cell-default-label**: `<default>` MUST be the title of the tools' shared default permission; when the group's tools have different defaults the item MUST read `Use each tool's default`.
- **cell-choose**: Choosing `Allow`, `Ask` or `Never` MUST call `onChange` with that value and every tool of the group; choosing the default item MUST call it with `nil` and every tool of the group.
- **cell-no-op**: Choosing the value a uniform cell already shows MUST still call `onChange`, so the host can clear a stale override; choosing it never changes any other cell.
- **cell-overridden-not-marked**: The cell MUST NOT mark whether a value is an override or a default; the default item names the default and `Use default` clears the override.

### Rows

- **row-title**: A group row MUST show its title, then its tool names joined with `, ` in the secondary text color, wrapping rather than truncating.
- **row-wrap-width**: The tool names MUST take their wrapping width from the row's column, never from their own text, and MUST receive it only after a layout pass, never inside one, so the table's layout converges at any width with no recursive pass and no AppKit exception.
- **column-align**: Each set's cells MUST line up in one column under its heading in every row, whatever the length of the row's title or tool names: the first column takes every point the set columns leave.
- **row-order**: Rows MUST follow the group order, then `Other`.
- **column-heading**: The first column heading MUST be `What it may do`, followed by the set titles in order.
- **no-selection**: Rows MUST NOT be selectable.

### Side effects

- **no-io**: The view and the group type MUST perform no network, file, database or secure-storage access.
- **group-pure**: `AgentPermissionGroup` and its resolution MUST be pure value logic with no AppKit import.
