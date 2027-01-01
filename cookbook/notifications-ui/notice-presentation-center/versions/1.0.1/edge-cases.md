
- **Restyle of a hidden notice**: does nothing (`hidden-skipped`); only `reshow` brings it back.
- **Rebroadcast of a hidden notice** (an urgency change): skipped while hidden.
- **Reshow of an expired or finished notice**: shown, because reshow bypasses lifecycle checks; the host decides whether to send it.
- **App restart**: `hiddenIDs` is forgotten; a reconcile may show a previously hidden active notice again.
- **Error states of a dependency**: none; the commands call presenters only.
- **Offline or disconnected state**: not applicable; the commands are in-process.
