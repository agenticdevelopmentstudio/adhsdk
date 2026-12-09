
- **Secrets are refused, not masked.** Answering an empty string or bullets
  would let a script believe it read or cleared a key; a refusal names the
  field and says why.
- **One editing type for Settings and scripts** (`AIProviderConfigEditing`),
  so adding, renaming and removing cannot drift between the two.
- **The template is make-only**: a provider's stored fields and model belong
  to its template, so another template is another provider.
