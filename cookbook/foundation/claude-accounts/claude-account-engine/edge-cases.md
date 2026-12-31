
- **Empty vault** (listing, MUST): `listing()` returns an empty account list and the live identity; it does not throw.
- **Unknown item** (reveal, MUST): `revealToken` returns nil and `refresh` throws `noSuchItem`; `token` answers `.noSuchItem`.
- **Empty name or token** (SHOULD): the engine does no check of its own on `name` or `token`; the in-process transport validates them before calling, per the design's `save_token` row. The sibling command recipe owns that wording.
- **Boundary lifetime** (MUST): expiry exactly `now + ensuringLifetime` is fresh; one second less refreshes.
- **A partly readable vault** (MUST): `complete-read-to-conclude` says which operations fail. Unmarking an account whose setup token could not be read therefore fails and names the keychain's error, instead of saying the account is no longer marked.
- **Vault failure** (MUST): `listing`, `revealToken`, `accountName(holdingToken:)`, `saveToken`, `saveLogin` and `forget` propagate the vault's error; `ClaudeAuthStore` catches it, sets `lastError` and, for a reveal, returns nil, as it does today.
- **Refresher failure** (MUST): the record is unchanged and the error propagates; the refresh token's state is the refresher error's `leftTokenUntouched`.
- **Renewal store fails** (MUST): a renewed credential that cannot be saved is logged and still installed, because the renewer already voided the saved one.
- **Lock timeout or unopenable lock** (MUST): the lock's error reaches the caller and nothing is written; a nil renewal and a closure renewal behave the same.
- **Concurrent switch and refresh** (MUST): they serialize through the lock. In-process busy refusal stays in `ClaudeAuthStore`; the engine itself has none.
- **Nested refresh inside a switch** (MUST): runs without waiting on itself because the lock is re-entrant.
- **Cancellation** (SHOULD): the engine has no cancellation handling of its own, and the design names none.
- **A mark removed while a start is under way** (MUST): `token` with `requiringMark` reads the mark under the lock, so an unmark that came first stops it. One that comes after the token was handed out stops the next start only.
- **A second write that fails** (MUST): an account with a login and a setup token takes two writes. When the second throws, the error reaches the caller and the first stays written; the same call again finishes it.
- **A leftover copy** (MUST): a file-keychain or legacy copy of a forgotten account may bring the account back into the list, as today, but never marked.
- **Offline** (MUST): a refresher whose request never left the Mac reports an untouched refresh token, so a switch installs the saved credential; a lost reply is uncertain and stops the switch.
- **Machine-wide login** (MUST): `token` answers `.machineLogin` and `refresh` throws `machineLogin`; neither spends its refresh token (`refresh-machine-login`).

