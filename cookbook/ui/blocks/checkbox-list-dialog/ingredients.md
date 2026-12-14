
| Name | Ingredient | Role | Required | Configuration |
|------|------------|------|----------|---------------|
| Dialog | [adhsdk.ingredient.ui.components.overlays.dialog](cookbook:972be0d0-a9f5-45cd-a23b-c8329410b3d1) | The modal shell: title, optional description, footer, close ×, focus trap, Escape, no backdrop dismissal | Yes | `max-w-lg`; `showClose` off while busy |
| Checkbox | [adhsdk.ingredient.checkbox](cookbook:a105b6cf-307d-4156-8b73-468f627f3c9b) | One box per row | Yes | controlled `checked`; `aria-labelledby` the label; `aria-describedby` the note |
| Button | [adhsdk.ingredient.ui.components.actions.button](cookbook:f3c25236-d72f-4a7b-839a-b7f335b3acd0) | Cancel (`ghost`, `sm`), confirm (`sm`), extra action (`outline`, `sm`) | Yes | disabled while busy |
| ErrorText | [adhsdk.ingredient.ui.components.inputs.error-text](cookbook:c9e70ad4-89c9-4c44-a2d6-a64da32a64af) | The one error line above the footer | Yes | the failure, else the host's `error` |

Composed shared primitive without its own ingredient: `BusyLock`, exported by `blocks/dialog-chrome.tsx`, a disabled and inert `fieldset` with `display: contents` that locks the list and the extra action while the confirm runs. The `RecordSettingsDialog` and `MultiStepDialog` blocks share it.

