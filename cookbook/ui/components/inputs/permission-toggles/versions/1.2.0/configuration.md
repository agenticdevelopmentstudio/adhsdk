
| Option | Type | Default | Description |
|--------|------|---------|-------------|
| `value` | `Crud` (object with `create`, `read`, `update`, `delete` boolean keys, in that canonical order, which fixes the button order C, R, U, D) | Required | Current CRUD permission state. |
| `parent` | `Crud` (optional) | `undefined` | Parent/ceiling permissions. Capabilities forbidden by parent cannot be toggled on. |
| `disabled` | `boolean` | `false` | When true, all buttons are non-interactive. |
| `hideBlocked` | `boolean` | `false` | Leave out the capabilities `parent` forbids instead of rendering them disabled. |
| `label` | `string` | `"CRUD permissions"` | What the toggles are the permissions of, for a page with several. |
| `onChange` | `(next: Crud) => void` | Required | Callback invoked when user toggles a button. A parent-blocked capability cannot be toggled (see **blocked-toggle-no-op**); other capabilities in `value` are passed through unchanged, even if they already violate `parent` (see **pass-through-other-keys**). |

