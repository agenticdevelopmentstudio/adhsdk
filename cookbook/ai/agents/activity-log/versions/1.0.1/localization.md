
The reason shown for a nil `reason` ("(no reason given)") and the undo reason prefix `Undo: ` are hardcoded English strings. The source has no localization layer; consumers own display.

| String Key | Default (en) | Context |
|-----------|-------------|---------|
| none (hardcoded) | (no reason given) | Shown by consumers for a nil `reason` |
| none (hardcoded) | Undo: <original summary> | The reason stored on an undo entry |

