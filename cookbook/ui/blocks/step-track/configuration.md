
| Option | Type | Default | Description |
|--------|------|---------|-------------|
| `steps` | `readonly string[]` | (required) | Step names in display order. |
| `current` | `number` | (required) | Index of the current step. -1 means none has started; the length of `steps` means all are done. |
| `failed` | `boolean` | `false` | The current step failed: it shows a cross, in red. |
| `className` | `string` | `undefined` | Extra classes for the list element. |

The module also exports `stepTrackState(index, current, failed = false)` and the type `StepTrackState`, the union of `done`, `current`, `failed` and `todo`.

