
Per notice id, as seen by the center: **not shown**, **on screen**, **hidden**. `reshow` moves any of them to on screen (or not shown, when the style has no items); `hide` moves any to hidden; `restyle` keeps on screen and leaves the others. A state change other than `unread` and a reconcile that covers the notice and drops it move hidden back to not shown.
