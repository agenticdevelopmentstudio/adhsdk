
- **Null / empty input**: The empty string is the only empty value the functions can receive (the parameters are non-optional `String` and `[String]`). An empty name, description or path is rejected as required (MUST); an empty body or empty content is accepted (MUST); an empty path array is accepted (MUST). The TypeScript source also answers `name is required`, `description is required` and `path is required` for a non-string value, and `body must be a string` or `content must be a string`; Swift's type system makes those cases unreachable, so the port has no equivalent.
- **Boundary values**: Each limit accepts exactly its maximum and rejects one more: 64, 1024, 100000, 255, 256000 and 32 (MUST).
- **Surrogate pairs**: An emoji outside the Basic Multilingual Plane counts as two units, so 512 of them fill the 1024-unit description limit and 513 exceed it (MUST).
- **Whitespace-only description**: A description of only JavaScript whitespace, including U+FEFF and the line separators U+2028 and U+2029, is blank; U+0085 is not whitespace and makes a description non-blank (MUST).
- **Path segments**: Only a whole segment equal to `..` is rejected; `a..b.md` and `.hidden` are valid; a trailing `/` and a doubled `//` produce an empty segment, which is not rejected (MUST NOT reject). The path `a/..` is rejected.
- **Absolute paths**: Only a leading `/` marks a path absolute; a Windows drive prefix such as `C:` is accepted unless it also contains a backslash.
- **Multiple problems**: Each function reports only the first failing rule in its fixed order and does not collect every problem (MUST).
- **Duplicate paths**: The first path found to repeat is named in the reason, and the set is scanned in array order (MUST).
- **Character-level matching**: The hyphen split, the `..` segment comparison and the `/` split run on Swift `Character`s, and path equality in the file set runs on canonical equivalence, while the hub works on UTF-16 units. The golden set holds no vector with a combining mark beside a separator or with canonically equivalent paths, so agreement in those cases is untested; see the open question on `path-equality-parity`.
- **Concurrent access**: Not applicable: the functions are pure and share no state, and the type is a caseless enum with only constants.
- **Error states**: Not applicable: no function throws; the failure channel is the returned reason string.
- **Offline / disconnected state**: Not applicable: the functions perform no I/O.
- **Cancellation and timeouts**: Not applicable: every function is synchronous and runs in time linear in its input.

