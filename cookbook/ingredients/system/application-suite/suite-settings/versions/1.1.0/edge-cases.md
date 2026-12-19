
- A shared key whose name holds a dot is never observed directly; the change stamp carries every change.
- An app's own write comes back through the stamp; the snapshot diff makes it silent when the value is the one already seen.
- A removal is a change: the key is published and reads its default.
- A binary without the `keychain-access-groups` entitlement cannot write the shared group; the write fails and is logged rather than falling back to a per-app item.
