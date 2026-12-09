
- A chat whose view has not loaded (made by `send message` with no window open) reads `connecting` until its session exists.
- A chat window reference held after the window closed answers empty values and no messages; setting its provider or model is refused.
- A model set on a chat window is stored against its provider, so every chat on that provider uses it next, as the window's chooser already does.
