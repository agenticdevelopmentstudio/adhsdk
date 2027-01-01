
| ID | Requirements | Input | Expected |
|----|-------------|-------|----------|
| empty-state-001 | title | `title="No items"` | Title text "No items" appears centered in container |
| empty-state-002 | dashed-border | Default props | Container has visible dashed border |
| empty-state-003 | minimum-height | Default props | Container height is at least 160px |
| empty-state-004 | optional-icon, icon-size | `icon={<svg />}` | Icon is rendered above title and its wrapper constrains the SVG to 24×24px |
| empty-state-005 | optional-description | `description="Try adding an item"` | Description text appears below title |
| empty-state-006 | optional-action | `action={<Button>Create</Button>}` | Action button appears below description |
| empty-state-007 | classname | `className="bg-red-100"` | Custom class is applied to container |
| empty-state-008 | centered-content | `title="Centered"` rendered inside a container constrained to 320px width | Title text is centered horizontally and vertically within the 320px-wide container |
| empty-state-009 | optional-icon, optional-description, optional-action | `title`, no other props | Only title is rendered; description, action, and icon wrappers are absent |
| empty-state-010 | title | Omit the `title` prop entirely | TypeScript compiler rejects the call with a type error (`title` is a required, non-optional prop) |
| empty-state-011 | optional-icon, optional-description | `icon={0}`, `description={0}` | A stray "0" is rendered for each, because the slots are truthiness-checked; `""` renders no wrapper |
| empty-state-012 | say-what-is-missing, no-internal-names | A site with no data, viewed by its manager | The state names "Page text", "Links" and "Attached file"; no schema key or element type name appears |
| empty-state-013 | say-how-to-supply-it | The same, for a reader who can push data | The description holds a copyable command naming the ecosystem, slug and key |
| empty-state-014 | audience-aware-copy | The same site, viewed by a visitor | One line, "Nothing has been published here yet"; no command; parts with no data are not drawn |
| empty-state-015 | empty-in-place | Some parts have data, one does not | The empty part shows its own waiting state in its place; the others render normally |
| empty-state-016 | error-retry | A read fails; separately, the record is gone | "Try again" is offered; separately, the way back is offered |
