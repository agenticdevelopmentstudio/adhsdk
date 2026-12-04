
| Name | Ingredient | Role | Required | Configuration |
|------|------------|------|----------|---------------|
| Dialog | [adhsdk.ingredient.ui.components.overlays.dialog](cookbook:972be0d0-a9f5-45cd-a23b-c8329410b3d1) | The modal shell: title, description, body, footer, close affordance | Yes | `showClose` follows the busy state; `initialFocus` is the input |
| Button | [adhsdk.ingredient.ui.components.actions.button](cookbook:f3c25236-d72f-4a7b-839a-b7f335b3acd0) | Cancel (ghost, small) and the confirm action (destructive, small) | Yes | disabled rules in Integration Requirements |
| Input | [adhsdk.ingredient.ui.components.inputs.input](cookbook:0f5b7167-b375-4f44-977b-566f720a453d) | Where the reader types the identifier | Yes | focused by the dialog on open (never `autoFocus`), no autocomplete, no spellcheck, placeholder is the value to type |
| Label | [adhsdk.ingredient.ui.components.inputs.label](cookbook:c5703986-6d14-4341-8719-b89e44f2ab80) | The input's accessible name | Yes | visible or screen-reader-only |
| ErrorText | [adhsdk.ingredient.ui.components.inputs.error-text](cookbook:c9e70ad4-89c9-4c44-a2d6-a64da32a64af) | The failure line under the input | Yes | renders nothing for an empty or null message |

