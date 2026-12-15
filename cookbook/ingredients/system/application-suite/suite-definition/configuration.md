
| Option | Type | Default | Description |
|--------|------|---------|-------------|
| `id` | string | none (required) | The suite's id, which is the host's bundle id. |
| `host` | member | none (required) | The hosting app. |
| `helpers` | [member] | `[]` | The helper apps, in the order they are listed. |
| `daemon` | member? | `nil` | The optional daemon. |
| `appGroupID` | string | none (required) | The App Group id the suite's apps share (team-prefixed on macOS). |
| `isSandboxed` | bool | `false` | Whether the suite's apps are sandboxed. |
| `sharedKeychainGroup` | string | `com.agenticdevelopmentstudio.shared` | The Keychain access group (without team prefix) the suite's secure shared settings are kept in. |
| `daemonDefaultRunMode` | run mode | `while-apps-run` | The run mode used while none is stored (Info.plist `ApplicationSuiteDaemonRunMode`). |
