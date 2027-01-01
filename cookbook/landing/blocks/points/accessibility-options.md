
| Option | Behavior |
|--------|----------|
| Reduce Motion | Not applicable: Points is a static list with no animations or transitions. |
| Increase Contrast | Delegated to CSS; the component sets no inline color, and colors come from host-supplied tokens in `blocks.css` (`--lp-ink-dim`, `--lp-ink`, `--lp-accent`). Parent styles SHOULD ensure sufficient contrast (see must-meet-wcag-aa-contrast ([adc.guideline.implementing.accessibility.accessibility](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/3d970d6a-2d71-48f3-9f84-69c1d823d6e8))). |
| Differentiate Without Color | Delegated to CSS; the component does not rely on color to distinguish content. The term is marked with bold weight (`<b>` element) and distinct in layout. |

