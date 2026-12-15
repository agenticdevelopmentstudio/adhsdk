
- A helper name with mixed case (`ADEmail`) is lower-cased in full; the scheme never keeps a capital.
- An id that is right but for its case is wrong: bundle ids are compared exactly, as the system compares them.
- Today's sibling ids (`com.agenticdevelopmentstudio.ademail`) are under another prefix and fail validation.
- A host-only suite (no helpers, no daemon) is valid.
