
**Decision**: The hub's `lib/skills/validation.ts` is the source of truth and the Swift enum mirrors it, with a shared golden set as the contract.
**Rationale**: The source doc comment says a rule changed on one side without the other should fail a test; both test suites read the same JSON file.
**Approved**: pending

**Decision**: Lengths are counted in UTF-16 code units.
**Rationale**: The hub counts JavaScript string length, and the source comment notes that a `Character` count would disagree on emoji and combining marks; vector 008 pins the case.
**Approved**: pending

**Decision**: Separators are found and compared on UTF-16 code units, not `Character`s.
**Rationale**: Swift's `hasPrefix`, `contains` and `split` on a `String` compare grapheme clusters, so a combining mark after `/`, `\` or `-` hides the separator: `"/\u{301}etc".hasPrefix("/")` is false. The hub works on code units, and the path rules are the guard against writing outside a skill's folder, so the device must see every separator the hub sees.
**Approved**: pending

**Decision**: Blankness uses a hand-written JavaScript whitespace set in `isJavaScriptWhitespace`.
**Rationale**: ECMAScript `trim` strips WhiteSpace and LineTerminator code points, which includes U+FEFF and excludes U+0085, a different set from Foundation's `whitespacesAndNewlines`; the source spells the set out so the device agrees with the hub's `description.trim() === ''` and the database CHECK.
**Approved**: pending

**Decision**: Every function returns `String?` (nil for valid) instead of throwing or returning a result type.
**Rationale**: The source documents "nil for a valid value and a short reason otherwise", which lets a golden-set test check one value at a time and lets a caller name the field in its own error.
**Approved**: pending

**Decision**: The name rule is expressed as hyphen-separated runs of ASCII letters and digits, not a regular expression.
**Rationale**: The source comment explains that an empty run means a leading, trailing or doubled hyphen; the hub states the same rule as `SKILL_NAME_PATTERN`, so the two spellings must stay equivalent.
**Approved**: pending

**Decision**: A path is checked for a leading slash, a backslash, a `..` segment, an empty segment and a `.` segment, and nothing more.
**Rationale**: The hub's comment gives the reasons: a leading `/` makes a path absolute, a `..` segment could climb out of the folder when a device writes the mirror to disk, and a backslash separates on one platform and is a character on another. An empty segment (`a//b`, a trailing `/`) or a `.` segment names the same file on disk as a shorter path, so two accepted paths would collide in a device's mirror while the hub's `(skill_id, path)` index saw two rows (adhbackend f9d3df71). Dots inside a segment are allowed.
**Approved**: pending

**Decision**: The first failing rule is reported, not all of them.
**Rationale**: The source returns at the first failure in each function; a caller that wants every problem must fix and call again.
**Approved**: pending

**Decision**: The file-set check validates only the count and duplicates, not each path or content.
**Rationale**: The source comment scopes it to "the count, and no path twice"; per-path and per-content rules have their own functions.
**Approved**: pending

