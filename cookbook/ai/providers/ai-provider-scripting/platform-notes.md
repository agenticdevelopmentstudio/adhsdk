
- **AppKit**: Cocoa Scripting, through the shared scripting router's element
  collection. Providers and fields are `NSObject` wrappers holding the
  configuration id and the field, reading the backing on every request; a
  field's specifier is a unique-id specifier on its provider's. The field's
  `value` is set by key-value coding on the wrapper, which reports its own
  refusals through the current script command.
