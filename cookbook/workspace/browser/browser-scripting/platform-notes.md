
- **AppKit**: Cocoa Scripting, through the shared scripting router's element
  collections; windows, tabs, visits, hidden items and extensions are
  `NSObject` wrappers whose `objectSpecifier` is a unique-id specifier on the
  application. The page commands suspend their Apple Event while the tool
  runs. A hidden item made by a script is pending until its store answers, and
  the make waits for it.
