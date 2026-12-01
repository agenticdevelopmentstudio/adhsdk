
Shared contract:

- **return-shape**: Every `…Problem` function MUST return `nil` when the value is valid and a short human-readable reason string when it is not.
- **pure**: Every function MUST be free of side effects and MUST NOT mutate its argument.
- **length-unit**: Every length limit MUST be measured in UTF-16 code units (`String.utf16.count`), not Swift `Character`s, because the hub counts JavaScript string length and a `Character` count would disagree on emoji and combining marks.
- **separator-unit**: The name rule's hyphen split and the path rules' leading-slash test, backslash test, `/` split, `..` comparison and `.` comparison MUST run on UTF-16 code units (`0x2D`, `0x2F`, `0x5C`, `[0x2E, 0x2E]` and `[0x2E]`), not Swift `Character`s, because a combining mark right after a separator joins it into a different `Character` and the hub's `startsWith`, `includes`, `split` and regular expression all see code units.
- **public-limits**: The type MUST expose the limits as public constants: `nameMax` 64, `descriptionMax` 1024, `bodyMax` 100000, `filePathMax` 255, `fileContentMax` 256000 and `filesMax` 32.
- **dependencies**: The component MUST depend only on Foundation.

Name (`nameProblem`):

- **name-required**: An empty name MUST yield `name is required`.
- **name-max**: A name longer than 64 UTF-16 code units MUST yield `name must be at most 64 characters`; a name of exactly 64 MUST be accepted.
- **name-shape**: A name MUST consist of one or more runs of lowercase ASCII letters `a` to `z` and digits `0` to `9`, joined by single hyphens; any other name MUST yield `name must be lowercase letters and digits joined by single hyphens`.
- **name-hyphens**: A leading, trailing or doubled hyphen, and a name that is a hyphen alone, MUST be rejected, because each produces an empty run between separators.
- **name-ascii-only**: An uppercase letter, a space, an underscore and any non-ASCII letter (such as `é`) MUST be rejected.
- **name-order**: The empty check MUST run first, the length check second and the shape check last, so an over-long name of invalid shape reports the length reason.

Description (`descriptionProblem`):

- **description-required**: A description with no non-whitespace character MUST yield `description is required`; the empty string is included.
- **description-whitespace-set**: Blankness MUST use the ECMAScript `String.prototype.trim` set (code points U+0009 to U+000D, U+0020, U+00A0, U+1680, U+2000 to U+200A, U+2028, U+2029, U+202F, U+205F, U+3000 and U+FEFF), not Foundation's `whitespacesAndNewlines`, which differs by including U+0085 and excluding U+FEFF.
- **description-max**: A description longer than 1024 UTF-16 code units MUST yield `description must be at most 1024 characters`; exactly 1024 MUST be accepted.
- **description-as-given**: The description is stored by the caller as given; trimming MUST only decide blankness, so a padded description MUST be accepted without change.
- **description-order**: The blank check MUST run before the length check.

Body (`bodyProblem`):

- **body-empty-allowed**: An empty body MUST be accepted, because a skill may be all description and files.
- **body-max**: A body longer than 100000 UTF-16 code units MUST yield `body must be at most 100000 characters`; exactly 100000 MUST be accepted.

File path (`filePathProblem`):

- **path-required**: An empty path MUST yield `path is required`.
- **path-max**: A path longer than 255 UTF-16 code units MUST yield `path must be at most 255 characters`; exactly 255 MUST be accepted.
- **path-relative**: A path that begins with `/` MUST yield `path must be relative`.
- **path-no-backslash**: A path containing a backslash MUST yield `path must not contain a backslash`.
- **path-no-dotdot**: A path with a segment, split on `/`, equal to `..` MUST yield `path must not contain a .. segment`; this covers `..`, `../x`, `a/../b` and `a/..`.
- **path-no-empty-segment**: A path with an empty segment, split on `/`, MUST yield `path must not contain an empty segment or end with /`; this covers `a//b`, `a/` and `dir/sub//`.
- **path-no-dot-segment**: A path with a segment, split on `/`, equal to `.` MUST yield `path must not contain a . segment`; this covers `.`, `./x`, `a/./b` and `a/.`.
- **path-dots-allowed**: A segment that merely contains dots, such as `a..b.md`, `.hidden`, `dir/.hidden/x`, `...` or `a/.../b`, MUST be accepted.
- **path-order**: The checks MUST run in this order: empty, length, leading slash, backslash, dot-dot segment, empty segment, dot segment.

File content (`fileContentProblem`):

- **content-empty-allowed**: Empty content MUST be accepted.
- **content-max**: Content longer than 256000 UTF-16 code units MUST yield `content must be at most 256000 characters`; exactly 256000 MUST be accepted.

File set (`fileSetProblem`, takes an array of paths and does not validate each path):

- **set-count**: A set of more than 32 paths MUST yield `a skill may have at most 32 files`; exactly 32 MUST be accepted and the empty set MUST be accepted.
- **set-no-duplicates**: A path that occurs twice in the set MUST yield `path <the path> appears twice`, naming the first path found to repeat.
- **set-case-sensitive**: Paths that differ only in letter case, such as `a.md` and `A.md`, MUST be treated as distinct and accepted.
- **set-order**: The count check MUST run before the duplicate check.
- **path-equality-parity**: The duplicate check MUST compare paths by their UTF-16 code units (a `Set<[UInt16]>` of `Array(path.utf16)`), as the hub's `Set<string>` and Postgres unique index do, so canonically equivalent but distinct paths, such as a precomposed `é.md` and `e` plus U+0301 `.md`, MUST be treated as two paths and accepted.

