
- **Secrets are refused, not masked.** Answering an empty string or bullets
  would let a script believe it read or cleared a key; a refusal names the
  field and says why.
- **One editing type for Settings and scripts** (`AIProviderConfigEditing`),
  so adding, renaming and removing cannot drift between the two.
- **A scratch home keeps its own providers** in one JSON file, secrets included, rather than a defaults suite and the Keychain: the real defaults domain and Keychain follow no test home, and a scratch file holding a test key is safer than a rehearsal editing the user's. The choice is made once, when the app composes its AI plugins coordinator (`AIProviderStorage.forLaunch()`), and every reader goes through the one installed backing.
- **The template is make-only**: a provider's stored fields and model belong
  to its template, so another template is another provider.
