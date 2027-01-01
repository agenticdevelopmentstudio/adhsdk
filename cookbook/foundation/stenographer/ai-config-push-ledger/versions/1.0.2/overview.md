
`AIConfigPushLedger` remembers which AI provider configuration ids one host has pushed to the daemon. A later push uses it to name exactly the configurations it dropped (`AIProviderConfigSync.removedConfigIds`), instead of asking the daemon to delete everything it was not sent.

The daemon's registry can be shared by several hosts; today the Stenographer app pushes it over XPC (no host pushes it over HTTP, which the daemon refuses). Each host keeps its own ledger under its own `key`, so none ever deletes a configuration it did not push itself. The ledger is a `Sendable` struct over `UserDefaults`, which stores the ids as a sorted array of UUID strings under the ledger's key.

