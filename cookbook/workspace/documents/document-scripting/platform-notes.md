
- **AppKit**: Cocoa Scripting, through the shared scripting router's element
  collection, with documents and document windows as `NSObject` wrappers
  whose `objectSpecifier` is a unique-id specifier on the application. `make`
  replies with a pending element the router waits on until an editor shows
  the file; `save` suspends its command until the writes finish.
