
**Decision**: The value carries the daemon's log subsystem as a third name, next to the two names people read.
**Rationale**: A subsystem is a reverse-DNS identifier that the host's own daemon code already logs under. Building one from the daemon's name would put the collector's entries under a different subsystem from the rest of the daemon, and a filter on the daemon's subsystem would miss them.
**Approved**: pending

**Decision**: The presenter takes the value with each call instead of holding it.
**Rationale**: `TriggerRowPresenter` is a set of pure functions with no state. A parameter keeps them pure and shows at each call which functions write a name.
**Approved**: pending

**Decision**: The network trigger's queue label is a constant of the module.
**Rationale**: Only a debugger or a crash report shows it, where the module's name says more than the app's, and the trigger needs nothing else from the host.
**Approved**: pending

