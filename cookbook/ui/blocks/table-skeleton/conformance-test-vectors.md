
| ID | Requirements | Input | Expected |
|----|-------------|-------|----------|
| table-skeleton-001 | status-role, status-label | `label="Loading data"` | `getByRole("status", { name: "Loading data" })` finds the root container |
| table-skeleton-002 | default-rows, header-bar | `label="Loading files"` (no `rows`) | The root holds 6 Skeleton elements: the first has the `h-4 w-1/3` classes, the other 5 have `h-7 w-full` |
| table-skeleton-003 | row-count | `label="Loading sites"` `rows={3}` | The root holds 4 Skeleton elements: 1 header and 3 rows |
| table-skeleton-004 | row-count | `label="Loading"` `rows={0}` | The root holds exactly 1 Skeleton element, the header; no row placeholders |
| table-skeleton-005 | placeholder-pulse, row-shape | `label="Loading"` `rows={2}` | Every child carries `data-slot="skeleton"` and the `animate-pulse` class; both rows carry `h-7 w-full` |
| table-skeleton-006 | bordered-box, row-gap | `label="Loading"` | The root's classes include `flex`, `flex-col`, `gap-2`, `rounded-lg`, `border`, `border-apt-border` and `p-3` |
| table-skeleton-007 | class-merge | `label="Loading"` `className="mx-4"` | The root's classes include `mx-4` alongside the base classes |
| table-skeleton-008 | no-interaction | `label="Loading"` `rows={5}` | The root contains no element with a non-negative `tabIndex`, and tabbing through the page never lands inside it |

