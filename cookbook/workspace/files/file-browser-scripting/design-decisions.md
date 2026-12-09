
- **`root` replaces the window.** A File Browser window is one folder's window
  (its id is that folder's row), so a new root is the breadcrumb's Browse: the
  window on the new folder takes the old one's frame. Its id changes with it,
  so a reference a script holds by id must be asked for again.
- **Expand and collapse are commands**, not a property, because they act on a
  path inside the tree rather than on the window.
