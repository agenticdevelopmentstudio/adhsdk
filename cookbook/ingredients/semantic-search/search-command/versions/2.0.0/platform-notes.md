
- **Swift**: the framework depends on `AgenticDeveloperHubSDKSemanticSearchStore`, `AgenticDeveloperHubSDKSemanticSearch`, `AgenticDeveloperHubSDKDatabase` and GRDB. Stdin's lines are read as they are asked for, which is what keeps `status` from waiting on a terminal. `DescriptorLines` and `DescriptorWriter` are the library's functions over a file descriptor, for a caller that is a process; such a caller ignores SIGPIPE itself (closed-stream), because that setting is the whole process's. `status` and `index` also read the engine's tables `semantic_documents` and `semantic_passages` directly, and `search` checks that `semantic_documents` is there. The conditions reach the engine as a `SemanticSearchFilter`, a subquery over the entries table. The cascade from `semantic_documents` needs foreign keys enforced on the connection, which is GRDB's default.

<!-- No `## Reference Implementations` section is authored. Record the code that implements this
ingredient with `cookbook-project ingredients implements <uuid|rdid> <location> --platform <p>` and
`cookbook-project ingredients confirm <uuid|rdid>`;
a compiled doc or skill shows those rows as a derived section here. -->

