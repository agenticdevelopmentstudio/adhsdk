
```
+--------------------------------------------+
| <title>                                [x] |
| <description>                              |
|                                            |
| <label, when showLabel>                    |
| [ <typed text or placeholder = value>    ] |
| <failure message, when there is one>       |
|                                            |
|                         [Cancel] [<confirm>] |
+--------------------------------------------+
```

- **Header**: the title above the description, from the shared dialog header.
- **Body**: one column, 8 px between the label, the input and the failure line (`gap-2`).
- **Footer**: Cancel (ghost) then the confirm button (destructive) at the right, from the shared dialog footer.
- **Close affordance**: the × at the top right, present only while the action is not running.
- **Size**: the shared dialog's own size; this component sets none.

Not applicable: the component has no responsive variant of its own; it does not use the dialog's phone-sheet option, so a small window gets the floating dialog.

