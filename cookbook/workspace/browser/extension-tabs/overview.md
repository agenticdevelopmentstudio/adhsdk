
A web extension asks for windows and tabs (`chrome.windows`, `chrome.tabs`).
This is the pair of adapters that answers for a Safari pane: one window for the
pane, and one tab for each of its tabs. It also tells the extension controller
what happens to them. Opening tabs and windows, and choosing which windows are
offered, belong to the extension host.

