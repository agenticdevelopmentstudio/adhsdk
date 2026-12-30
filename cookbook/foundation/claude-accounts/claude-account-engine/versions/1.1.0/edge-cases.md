
- **Empty vault** (listing, MUST): `listing()` returns an empty account list and the live identity; it does not throw.
- **Unknown item** (reveal, MUST): `revealToken` returns nil and `refresh` throws `noSuchItem`; `token` answers `.unavailable`.
- **Empty name or token** (SHOULD): the engine does no check of its own on `name` or `token`; the in-process transport validates them before calling, per the design's `save_token` row. The sibling command recipe owns that wording.
- **Boundary lifetime** (MUST): expiry exactly `now + ensuringLifetime` is fresh; one second less refreshes.
- **Vault failure** (MUST): `listing`, `revealToken`, `accountName(holdingToken:)`, `saveToken`, `saveLogin` and `forget` propagate the vault's error; `ClaudeAuthStore` catches it, sets `lastError` and, for a reveal, returns nil, as it does today.
- **Refresher failure** (MUST): the record is unchanged and the error propagates; the refresh token's state is the refresher error's `leftTokenUntouched`.
- **Renewal store fails** (MUST): a renewed credential that cannot be saved is logged and still installed, because the renewer already voided the saved one.
- **Lock timeout or unopenable lock** (MUST): the lock's error reaches the caller and nothing is written; a nil renewal and a closure renewal behave the same.
- **Concurrent switch and refresh** (MUST): they serialize through the lock. In-process busy refusal stays in `ClaudeAuthStore`; the engine itself has none.
- **Nested refresh inside a switch** (MUST): runs without waiting on itself because the lock is re-entrant.
- **Cancellation** (SHOULD): the engine has no cancellation handling of its own, and the design names none.
- **Offline** (MUST): a refresher whose request never left the Mac reports an untouched refresh token, so a switch installs the saved credential; a lost reply is uncertain and stops the switch.
- **Machine-wide login** (MUST): `token` answers `.machineLogin` and `refresh` throws `machineLogin`; neither spends its refresh token (`refresh-machine-login`).

