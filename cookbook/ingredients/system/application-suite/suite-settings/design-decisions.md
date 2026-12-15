
**Decision**: Cross-process changes are seen by key-value observing a dot-free change stamp key, then diffing the shared keys.
**Rationale**: Observing a key whose name holds a dot never fires (KVO reads it as a key path), and the shared keys' names already hold dots; the stamp keeps the observation on the defaults suite, as the contract's decision 15 says, without renaming any key.
**Approved**: pending

**Decision**: Under a scratch home the shared preferences are a defaults suite named by the absolute path of a file in the scratch data area.
**Rationale**: cfprefsd serves such a suite to every process and reports its changes to observers as it does for a group suite, so two processes under one scratch home see each other's changes, and nothing reaches the real group suite.
**Approved**: pending
