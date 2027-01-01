
Where a record's settings open as a dialog, they open in this one. It is a
modal over the record's detail: a section list on the left, the chosen
section on the right, and one footer with Cancel then Save at the bottom
right. Every section edits one draft, and Save writes the whole draft at
once. The dialog keeps one size whichever section is showing.

It is opened from the record's button bar, by a "Settings…" button at the
right end of the bar
([adhsdk.ingredient.ui.blocks.button-bar](cookbook:81db83fc-b30c-4ba3-b4d5-572dc8b4e335),
settings-at-the-right). Sites is the first feature built on it (the
adh-sites-ui redesign, 2026-12-03).

It is one of two settings patterns in the hub. Teams, Organizations and
Ecosystems keep their settings as panes: a "Settings" row ends their list
(`settingsLast`, under a divider) and opens a settings pane in the detail,
built from editor sections with a button bar. That pattern stays where a
record's settings are a place to browse, with sub-topics of their own. The
dialog is for a record whose settings are a short, bounded set that the
reader edits and leaves, so the record itself stays in view behind it.

