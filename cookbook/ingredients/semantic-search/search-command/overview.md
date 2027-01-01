
`semantic-search` puts a command line in front of `SemanticSearchStore`, the semantic and keyword search engine specified in `docs/specs/ingredients/semantic-search.md`. This ingredient is the whole command: its arguments, its protocol, its exit codes and its operations. It lives in a library, the framework `AgenticDeveloperHubSDKSemanticSearchCLI` (`packages/apple/AgenticDeveloperHubSDK/SemanticSearchCLI/`), behind one entry function.

The executable that connects a process to the library, and the script that builds it, are the recipe `cookbook/ingredients/semantic-search/search-command-build`. The Python wrapper over the built command is `cookbook/ingredients/apt-local/search-client`.

It has three operations: `status` says what a database holds, `index` fills it, and `search` answers queries over it.

