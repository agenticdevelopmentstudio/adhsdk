
The state is per step, set by position against `current` and by `failed`. The component has no pressed, hover, disabled, focused or loading state.

| State | Appearance change |
|-------|------------------|
| done | Green outlined mark with a tick; muted name; hidden text " (done)" |
| current | Gold filled mark with the step number in bold; gold name; `aria-current="step"` |
| failed | Red filled mark with a cross in bold; red name; `aria-current="step"`; hidden text " (failed)" |
| todo | Border-colour outlined mark with the step number; dim name |
| Pressed | Not applicable: the component has no interactive element and no pressed style. |
| Disabled | Not applicable: nothing in the component can be operated, so it has nothing to disable. |
| Focused | Not applicable: no element is focusable and the source defines no focus style. |
| Loading | Not applicable: the component renders from props and never fetches; the `current` state is the in-progress indication and there is no spinner. |

