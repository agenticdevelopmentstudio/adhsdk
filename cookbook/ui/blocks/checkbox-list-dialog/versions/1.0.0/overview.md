
A dialog in `@adh-sdk/ui/blocks` that asks which of a list of things to choose. There is one row per thing, each with a checkbox, a label, an optional detail beside the label and an optional note under it. Cancel and a confirm button sit in the footer, and the host names the confirm button's label ("Save", "Upload"). Use it when the reader must pick any number of items from a list the host already has, and the choice is made and sent as a whole. A choice of exactly one item, or a form with typed fields, belongs to another dialog.

The host hands the dialog the state it has (each row's `checked`) and reads back the ids that end up checked. The dialog keeps the reader's toggles itself until it closes, so a host never mirrors them. With no rows the dialog shows the host's empty message, and the host may offer one extra action (its first consumer uses "Add a file list"), which usually adds a row.

The confirm is asynchronous and owned by the host. While it runs the list and both buttons are held and nothing dismisses the dialog. A failure shows inside the dialog and leaves it open; success closes it. Closing forgets the toggles, so every opening starts from the rows.

First consumer: the Files topic of the Sites feature, where an element is checked for each part of a page that shows a file (`SiteFilesPane.tsx`). The block sits in the same family as the other fixed dialogs that share the `BusyLock` from `dialog-chrome.tsx`.

