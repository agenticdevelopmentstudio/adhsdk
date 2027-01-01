
| State | Appearance change |
|-------|------------------|
| Default | Bordered block with the code, the optional label and the copy button |
| With language | The uppercase label appears to the left of the copy button |
| Without language | No label; only the copy button sits in the corner |
| Copied | The copy button flashes a check in `apt-green` for 1200ms; this state belongs to the copy button, the snippet itself does not change |
| Overflowing | A horizontal scrollbar appears on the `pre` when a line is wider than the block; with `wrap`, the line wraps instead and the block grows taller |
| Pressed | Not applicable: the snippet is not a control; only the nested copy button is pressable, and it owns its own pressed styling. |
| Disabled | Not applicable: the component has no disabled prop or styling. |
| Focused | Not applicable: the snippet adds no focus styling; the nested copy button is the only focusable element it renders. |
| Loading | Not applicable: the code is a synchronous prop and nothing loads. |

