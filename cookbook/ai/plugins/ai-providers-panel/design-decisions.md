
- **Decision**: Reuse each configuration's editor across an add or a remove
  instead of rebuilding every page.
  **Rationale**: Rebuilding would discard the in-progress edits of
  configurations the change never touched.
  **Approved**: pending
- **Decision**: Registry mode is an opt-in option set, not a second panel.
  **Rationale**: Hosts that keep their configurations in their own settings keep today's panel unchanged; a host that shares the registry gets Roles, status, thinking and tests from the same list, editor and add flow, so the two modes cannot drift apart.
  **Approved**: pending
- **Decision**: The panel reads the registry through a configuration backing, not directly.
  **Rationale**: The list model and editor already read and write through the configuration store's backing, so a registry-backed backing gives them the registry's entries, secrets and change stream with no change to their add, rename, remove and secret handling; only the new rows talk to the registry's own API.
  **Approved**: pending
- **Decision**: Status dots use `reachability`, never `test`.
  **Rationale**: Every enabled row is probed on each registry change; a model round trip per row would cost tokens. Listing models proves the connection at no cost, and the last real test result stays in the Status line.
  **Approved**: pending
- **Decision**: A role has one entry on the Roles page, and choosing one moves the role.
  **Rationale**: Agents ask for a role and the registry takes the first enabled holder; showing and setting one holder makes that unambiguous (`assignRole` clears the others).
  **Approved**: pending
- **Decision**: When a configuration's template no longer resolves, clear
  its stored values through the plugin's shared field list.
  **Rationale**: The delete confirmation promises to remove "any API key";
  without the fallback, a configuration whose plugin was removed or whose
  template was renamed would leave its key in secure storage.
  **Approved**: pending
