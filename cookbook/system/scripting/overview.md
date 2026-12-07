
Three small, independent primitives that give an app AppleScript and
scripting-dictionary support without each app-shell reimplementing the same
cross-context bridging boilerplate. A script-running operation compiles and
executes an AppleScript source string and returns a structured result instead
of an unrepresentable failure. A command base is what a scriptable command
handler inherits from so its command-handling override runs on a single,
serialized execution context without each handler re-deriving that bridge by
hand. An element-locator helper builds the scripting locator a scriptable
wrapper returns for an element that hangs directly off the application (a
pane, tab, project window, or terminal session). All three live in one
scripting module and are re-exported through the toolkit's feature layer so
existing call sites keep working. The script-running operation depends only
on the platform's foundational, UI-free layer; the command base and the
element-locator helper additionally depend on the platform's UI framework.

Above those primitives sits the machinery that makes a feature scriptable
once, for every app that composes it, with no scripting code in any app
target. A feature's dictionary fragment, its scriptable classes, its commands
and its element registrations live in the toolkit beside the feature; an app
gets a feature's scripting by composing the feature.

- **A composed dictionary.** Each feature ships one dictionary fragment
  (`<Feature>.sdef-fragment`, root `<fragment feature="<AppFeature subclass>">`)
  in its own scripting folder; a fragment with no `feature` attribute is a base
  fragment and goes into every app (the Standard Suite, the app commands and
  the window commands). A discovery step finds every feature subclass in the
  toolkit and every one an app's composition sources construct, so an app's
  dictionary is the base fragments plus the fragment of each feature it
  constructs, and nothing lists an app's features a second time. A composer
  merges the fragments deterministically (suites by code, application
  class-extensions into one, sorted output) and refuses clashes; a build-phase
  template writes the result into the bundle before signing.
- **Application-level routing.** A scripting application delegate is the base
  class of every app's delegate and owns the app's scripting router: a key on
  the application object, and the scripting key-value entry points for lookup
  by unique ID or name and for insert and remove, reach the router, and an
  unknown key gets the scripting bridge's ordinary unknown-key error. An app's
  whole scripting code is registering its features with the router once.
- **An element registry.** A feature registers each element collection it
  serves on the application object; the router then serves the collection,
  lookup by unique ID and by name, and make, delete, duplicate, move and
  property set, refusing what the model does not support with an
  operation-not-supported error that names the class.
- **Standard Suite commands** (make, delete, duplicate, move) that resolve to
  the registered collections and fall back to the scripting bridge's own
  commands for anything no collection claims.
- **A coverage check** that reports, per app, the features it composes, the
  features missing a fragment or a registration, and any app-target file that
  carries scripting code, and fails while anything is missing.
- **An accessibility audit** that walks a running app's windows, menu bar and
  status-item menu by process id and reports interactive elements missing a
  role, label, identifier, readable value or action, and identifiers repeated
  within a window, under the identifier rule `<feature>.<element>[.<id>]`;
  menu items get identifiers from their menu path.

