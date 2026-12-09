
- A tab closed between a script reading it and acting on it answers `-1728` (no such object).
- `URL` given without a scheme (`example.com`) is loaded as `https://example.com`; text with a space is refused.
- `click element` and `type text` bring their tab to the front of its window first, because the tools act on the window's front tab.
- A hidden item made with `for agent:true` is in the agent's list; deleting it removes it from that list.
