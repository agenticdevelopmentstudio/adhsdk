
- **Role**: The view MUST be one accessibility element with the text-area role, the role description "terminal", the label "Terminal" unless one was set, and as its value the screen as it stands now (the last rows of the buffer, trailing blanks trimmed), so a screen reader or a model can read what the terminal shows.
- **Label**: "Terminal" by default; each terminal session also gives its view the identifier `terminal.<session id>`.
- **Press**: Pressing the element MUST make the view the window's first responder without bringing the window forward.
- **Announce state changes**: Not applicable: this view defines no
  disabled or loading state of its own to announce (see States).
- **Keyboard navigation**: Tab is the terminal's own key; Control-Tab and Control-Shift-Tab MUST move the focus to the next and previous stop of the same reading-order cycle Tab follows everywhere else in the window, so a keyboard user can leave the terminal and reach every control, buttons included.
- **Minimum tap target**: Not applicable — this view defines no
  tap/click target of its own; it inherits the underlying terminal
  engine's full-bounds hit area unmodified and sets no separate frame or
  size constraint.
- **contrast-ratio**: the caret color and text color are caller-supplied values applied verbatim (see **filled-caret-color**, **hollow-text-color**); the view performs no contrast computation of its own (see Design Decisions).

