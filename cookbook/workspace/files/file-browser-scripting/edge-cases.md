
- Setting `root` to the folder of another open File Browser window brings that window into this one's frame and closes this one.
- `expand folder` on a folder deep in the tree expands every ancestor first; one whose parent has not loaded its children yet is retried.
- `collapse folder` on a folder already collapsed replies true.
- A path given with `~` or through a symbolic link is matched by its canonical path.
