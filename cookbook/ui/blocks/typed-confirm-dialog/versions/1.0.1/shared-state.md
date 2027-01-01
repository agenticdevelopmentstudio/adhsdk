
| State | Source | Consumer | Direction | Mechanism |
|-------|--------|----------|-----------|-----------|
| typed text | the input | the armed rule | one-way | local state, reset when `open` becomes false |
| busy | `onConfirm` running | both buttons, the close affordance, the confirm label | one-way | local state, set around the awaited action |
| failure message | the thrown value | the failure line, the input's invalid mark | one-way | local state, cleared at the next confirm and on close |
| `open` | the caller | the dialog | one-way | controlled prop; the dialog never opens or closes itself |

