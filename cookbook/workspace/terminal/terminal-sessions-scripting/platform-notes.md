
- **AppKit**: Cocoa Scripting, through the shared scripting router's
  element collection, with the sessions as `NSObject` wrappers whose
  `objectSpecifier` is a unique-id specifier on the application. A refused
  read sets the current script command's error number and string and returns
  nil, since a key-value read cannot throw.
