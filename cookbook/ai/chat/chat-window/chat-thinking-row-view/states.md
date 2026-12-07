| State | Appearance change |
|-------|------------------|
| Streaming, expanded (default while streaming) | Label `Thinking…`, `▾`, body shows the text so far |
| Streaming, reader collapsed | Label `Thinking…`, `▸`, body hidden; text still accumulates |
| Finished, collapsed (default once finished) | Label `Thought for N s`, `▸`, body hidden |
| Finished, reader opened | Label `Thought for N s`, `▾`, body shows the full text |
| Finished, reader closed while streaming | Stays collapsed |
| Empty text | Disclosure line only; no body in any state |
| Hover / pressed | The platform's own pointer feedback; the component adds none |
| Focused | Not applicable to the row itself; the disclosure control is a standard focusable control |
