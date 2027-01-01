
- **AppKit**: the center is `@MainActor`; presenters are AppKit windows.
- **Compose / React**: a presenter controller with `show`, `hide` and `restyle` over a notification queue; keep a hidden-id set beside the queue.
