
- **AppKit**: Cocoa Scripting, through the shared scripting router's element
  collection. Chat windows are `NSObject` wrappers holding the window
  controller weakly; messages are snapshots whose specifier is a unique-id
  specifier on their chat window's (`containedElementSpecifier`). The
  commands decode `in` as the File Browser commands do.
