
| State | Source | Consumer | Direction | Mechanism |
|-------|--------|----------|-----------|-----------|
| `open` | Host | Dialog, close reset | one-way | prop; the dialog asks to close through `onClose` |
| `rows` (id, label, detail, note, checked, disabled) | Host | Row list | one-way | prop |
| toggles (map of id to the reader's choice, held only where it differs from the row's `checked`) | CheckboxListDialog | Each row's box, the confirm set | two-way inside the dialog | component state, reset when `open` turns false |
| checked set | CheckboxListDialog | Host's `onConfirm` | one-way up | callback argument, built from `rows` at the moment of confirm |
| `busy` | CheckboxListDialog | BusyLock, buttons, ×, extra action | one-way | component state, set around `onConfirm` |
| failure | CheckboxListDialog | Error line | one-way | component state, set from the thrown value |
| `error` | Host | Error line | one-way | prop, shown only when there is no failure |
| `extraAction` | Host | Extra button | one-way up on activation | prop with an `onClick` callback |

