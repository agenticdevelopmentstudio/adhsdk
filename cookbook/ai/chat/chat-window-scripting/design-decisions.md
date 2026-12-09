
- **The model is stored, the provider is not.** The chat session reads the
  provider's stored model on every turn, so a model a script sets must be
  stored to be used, as the window's chooser does; the provider pop-up
  never stored a default, so a scripted provider does not either.
- **`chat visible` false closes rather than hides**, as `hide chat` does: an
  ordered-out chat keeps its session and nothing can reach it again.
