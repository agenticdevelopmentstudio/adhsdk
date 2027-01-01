
| Version | Date | Author | Summary |
|---------|------|--------|---------|
| 1.7.1 | 2027-01-01 | Mike Fullerton | Compliance cites guideline rules in place of the retired compliance checks |
| 1.7.0 | 2026-12-06 | Mike Fullerton | Add thinkingBudgetTokens, the role catalog and assignRole, migration models-v2 (model_status, model_usage), the consumer init argument with an hourly usage throttle, ModelTestResult tools and thinking, status(for:), statuses(), consumers(of:) and reachability(_:) |
| 1.6.0 | 2026-12-06 | Mike Fullerton | Registry secrets get their own Keychain accounts (model-registry. prefix); import copies them; legacy entries migrated at open |
| 1.5.0 | 2026-12-06 | Mike Fullerton | Import compares template, model and secret values too |
| 1.4.0 | 2026-12-06 | Mike Fullerton | plugins() lists a plugin with both a loadable and a refused copy once, accepted |
| 1.3.0 | 2026-12-06 | Mike Fullerton | app-import-once reads through the installed config backing; a configuration with an unreadable secret fails and is retried, never imported without it |
| 1.2.0 | 2026-11-25 | Mike Fullerton | Atomic create (duplicate error), secret rollback on a failed write, list skips and logs a corrupt row, refused plugins listed with loadError (pluginIncompatible). |
| 1.1.0 | 2026-11-25 | Mike Fullerton | Add app-import and app-import-once: ModelRegistryImport copies an app's provider configurations into the registry once (MR-051, 052) |
| 1.0.0 | 2026-11-25 | Mike Fullerton | Initial creation |
