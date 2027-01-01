
| State | Appearance change |
|-------|------------------|
| Default | The image, or the unavailable box when `src` is absent, with the caption below when given. |
| Loading | The browser's own lazy loading; the component draws no placeholder while the image is in flight. |
| Failed | After an error event the image is replaced by the unavailable box; the caption stays. |
| Retrying | A changed `src` no longer matches the `src` that failed, so the image is attempted again on the same render. |
| Pressed | Not applicable: the component is not interactive. |
| Disabled | Not applicable: the component is not interactive. |
| Focused | Not applicable: the component is not focusable. |

