
- **Xcode**: the project is separate from the SDK's, which holds only frameworks and test bundles and is referenced by other repos. A build rule turns `VERSION` into the Swift source that holds the version, so a change to the file rebuilds it. The executable's run path is `@executable_path/Frameworks`.
- **Python**: `build.py` uses the standard library and the checkout's `tools/apple/embed_transitive_frameworks.py`, which reads what a binary loads. It starts `xcodebuild` and the built command through one function and reads what a binary loads through another; a test replaces both.

<!-- No `## Reference Implementations` section is authored. Record the code that implements this
ingredient with `cookbook-project ingredients implements <uuid|rdid> <location> --platform <p>` and
`cookbook-project ingredients confirm <uuid|rdid>`;
a compiled doc or skill shows those rows as a derived section here. -->

