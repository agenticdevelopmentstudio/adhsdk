---
id: 9515da86-97fd-40b8-b960-36b4eecc5e8d
title: "Skill Validator"
type: ingredient
version: 1.0.5
status: review
language: en
created: 2026-11-29
modified: 2027-01-01
author: Mike Fullerton
copyright: 2026 Mike Fullerton
license: MIT
summary: "Device-side rules for a persona skill and its files: name, description, body, path, content and file set, each answering nil or a short reason."
platforms:
  - swift
  - macos
tags:
  - foundation
  - text
  - validation
  - skills
depends-on: []
related: []
references: []
approved-by: ""
approved-date: ""
---

# Skill Validator

## Overview

`SkillValidator` is a public caseless enum of static constants and pure functions that decide whether a persona skill, and the files that travel with it, meet the rules the hub enforces. It is applied in one place: adh-daemon's `MirrorServer` runs it, through `MirrorWriteValidators`, on an offline create or update of `persona.skills` or `persona.skill_files` before the write is staged, and answers a refused write with a 400. Nothing in this SDK calls it, and the generic sync push does not check rows, so a skill row staged by any other path is checked only by the hub's push hooks and a bad one comes back as that op's `invalid_data`. Every function answers `nil` for a valid value and a short reason string otherwise.

It mirrors the backend's `src/adh/src/lib/skills/validation.ts`, which is the source of truth (its functions `skillNameProblem`, `skillDescriptionProblem`, `skillBodyProblem`, `skillFilePathProblem`, `skillFileContentProblem` and `skillFileSetProblem` and its `SKILL_*_MAX` constants correspond one to one). The two sides are held together by a shared golden set, `packages/apple/AgenticDeveloperHubSDK/Tests/AgenticDeveloperHubSDKCoreTests/Fixtures/skill-validation.json`. The Swift test `SkillValidatorTests` and the backend test `src/adh/test/skill-validation-vectors.test.ts` both read that one file, so a rule changed on one side without the other fails a test. A port is conformant when it agrees with every vector in the golden set.

## Behavioral Requirements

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

## Appearance

Not applicable — this is a set of pure validation functions, not a visual component.

## States

Not applicable — this is a stateless caseless enum, not a visual component; its functions hold no state between calls.

## Accessibility

Not applicable — this is a set of pure validation functions, not a visual component.

## Conformance Test Vectors

Vectors 001 to 025 and 030 to 032 are drawn from the golden set, which `SkillValidatorTests` runs as `nameVectorsAgree`, `descriptionVectorsAgree`, `bodyVectorsAgree`, `filePathVectorsAgree`, `fileContentVectorsAgree` and `fileSetVectorsAgree`. A repeat spec such as `a` times 64 means that character repeated 64 times.

| ID | Requirements | Input | Expected |
|----|-------------|-------|----------|
| skill-validator-001 | name-shape | `nameProblem("code-review")`, `"v2-notes"`, `"123"`, `"a"` (test: nameVectorsAgree). | `nil` for each. |
| skill-validator-002 | name-max | `nameProblem` of `a` times 64, then `a` times 65 (test: nameVectorsAgree). | `nil`, then `name must be at most 64 characters`. |
| skill-validator-003 | name-required | `nameProblem("")` (test: nameVectorsAgree). | `name is required`. |
| skill-validator-004 | name-hyphens | `nameProblem("code--review")`, `"-code"`, `"code-"`, `"-"` (test: nameVectorsAgree). | The shape reason, `name must be lowercase letters and digits joined by single hyphens`, for each. |
| skill-validator-005 | name-ascii-only | `nameProblem("Code-Review")`, `"code review"`, `"code_review"`, `"café"` (test: nameVectorsAgree). | The shape reason for each. |
| skill-validator-006 | description-max, description-as-given | `descriptionProblem` of `"Reviews a change."`, `"x"`, `"  padded  "`, and `a` times 1024 (test: descriptionVectorsAgree). | `nil` for each. |
| skill-validator-007 | description-max | `descriptionProblem` of `a` times 1025 (test: descriptionVectorsAgree). | `description must be at most 1024 characters`. |
| skill-validator-008 | length-unit, description-max | `descriptionProblem` of the emoji U+1F600 times 512, then times 513 (test: descriptionVectorsAgree). | `nil` (1024 UTF-16 units), then `description must be at most 1024 characters` (1026 units, though only 513 `Character`s). |
| skill-validator-009 | description-required | `descriptionProblem("")`, `" "`, and a space, tab, newline, space string (test: descriptionVectorsAgree). | `description is required` for each. |
| skill-validator-010 | description-whitespace-set | `descriptionProblem("\u{FEFF}")` and `descriptionProblem("\u{0085}")` (derived from the `isJavaScriptWhitespace` set; not in the golden set). | `description is required` for U+FEFF, which JavaScript trims; `nil` for U+0085, which JavaScript does not trim. |
| skill-validator-011 | body-empty-allowed, body-max | `bodyProblem("")`, `"# Steps\n\nDo the thing."`, and `a` times 100000 (test: bodyVectorsAgree). | `nil` for each. |
| skill-validator-012 | body-max | `bodyProblem` of `a` times 100001 (test: bodyVectorsAgree). | `body must be at most 100000 characters`. |
| skill-validator-013 | path-dots-allowed | `filePathProblem("notes.md")`, `"notes/guide.md"`, `"a..b.md"`, `".hidden"`, `"dir/.hidden/x"` (test: filePathVectorsAgree). | `nil` for each. |
| skill-validator-014 | path-max | `filePathProblem` of `a` times 255, then 256 (test: filePathVectorsAgree). | `nil`, then `path must be at most 255 characters`. |
| skill-validator-015 | path-required | `filePathProblem("")` (test: filePathVectorsAgree). | `path is required`. |
| skill-validator-016 | path-relative | `filePathProblem("/etc/passwd")` (test: filePathVectorsAgree). | `path must be relative`. |
| skill-validator-017 | path-no-dotdot | `filePathProblem("..")`, `"../x"`, `"a/../b"`, `"a/.."` (test: filePathVectorsAgree). | `path must not contain a .. segment` for each. |
| skill-validator-018 | path-no-backslash | `filePathProblem("a\\b.md")`, the string `a`, backslash, `b.md` (test: filePathVectorsAgree). | `path must not contain a backslash`. |
| skill-validator-019 | content-empty-allowed, content-max | `fileContentProblem("")`, `"text"`, and `a` times 256000 (test: fileContentVectorsAgree). | `nil` for each. |
| skill-validator-020 | content-max | `fileContentProblem` of `a` times 256001 (test: fileContentVectorsAgree). | `content must be at most 256000 characters`. |
| skill-validator-021 | set-count | `fileSetProblem([])`, `["a.md", "b.md"]`, and the 32 paths `f0.md` to `f31.md` (test: fileSetVectorsAgree). | `nil` for each. |
| skill-validator-022 | set-count | `fileSetProblem` of the 33 paths `f0.md` to `f32.md` (test: fileSetVectorsAgree). | `a skill may have at most 32 files`. |
| skill-validator-023 | set-no-duplicates | `fileSetProblem(["a.md", "b.md", "a.md"])` (test: fileSetVectorsAgree). | `path a.md appears twice`. |
| skill-validator-024 | set-case-sensitive | `fileSetProblem(["a.md", "A.md"])` (test: fileSetVectorsAgree). | `nil`. |
| skill-validator-025 | public-limits | Read `nameMax`, `descriptionMax`, `bodyMax`, `filePathMax`, `fileContentMax`, `filesMax` (constants in SkillValidator.swift). | 64, 1024, 100000, 255, 256000, 32. |
| skill-validator-026 | name-order | `nameProblem` of `A` times 65 (derived from the function's check order; not in the golden set). | `name must be at most 64 characters`, not the shape reason. |
| skill-validator-027 | description-order | `descriptionProblem` of 1025 spaces (derived from the check order; not in the golden set). | `description is required`, not the length reason. |
| skill-validator-028 | path-order | `filePathProblem` of `/` followed by 255 `a` characters (derived from the check order; not in the golden set). | `path must be at most 255 characters`, not `path must be relative`. |
| skill-validator-029 | set-order | `fileSetProblem` of 33 paths including a duplicate (derived from the check order; not in the golden set). | `a skill may have at most 32 files`. |
| skill-validator-030 | path-equality-parity | `fileSetProblem(["\u{00E9}.md", "e\u{0301}.md"])`, a precomposed and a decomposed `é` (test: fileSetVectorsAgree). | `nil`: the two paths differ in UTF-16 units. |
| skill-validator-031 | separator-unit, path-relative, path-no-backslash, path-no-dotdot | `filePathProblem` of `"/\u{301}etc/passwd"`, `"../\u{301}x"`, `"a/../\u{301}b"`, `"a\\\u{301}b"`, then `"a/\u{301}b.md"` and `"..\u{301}/x"` (test: filePathVectorsAgree). | `path must be relative`, `path must not contain a .. segment` twice, `path must not contain a backslash`, then `nil` for the last two. |
| skill-validator-032 | separator-unit, name-shape | `nameProblem("a-\u{301}b")` and `nameProblem("code-\u{301}")` (test: nameVectorsAgree). | The shape reason for each. |
| skill-validator-033 | path-no-empty-segment | `filePathProblem("a//b")`, `"a/"`, `"dir/sub//"` (test: filePathVectorsAgree). | `path must not contain an empty segment or end with /` for each. |
| skill-validator-034 | path-no-dot-segment, separator-unit | `filePathProblem(".")`, `"./x"`, `"a/./b"`, `"a/."`, `"a/./\u{301}b"` (test: filePathVectorsAgree). | `path must not contain a . segment` for each. |
| skill-validator-035 | path-dots-allowed, separator-unit | `filePathProblem("...")`, `"a/.../b"`, `".\u{301}/x"`, `"a/\u{301}/b"` (test: filePathVectorsAgree). | `nil` for each. |

## Edge Cases

- **Null / empty input**: The empty string is the only empty value the functions can receive (the parameters are non-optional `String` and `[String]`). An empty name, description or path is rejected as required (MUST); an empty body or empty content is accepted (MUST); an empty path array is accepted (MUST). The TypeScript source also answers `name is required`, `description is required` and `path is required` for a non-string value, and `body must be a string` or `content must be a string`; Swift's type system makes those cases unreachable, so the port has no equivalent.
- **Boundary values**: Each limit accepts exactly its maximum and rejects one more: 64, 1024, 100000, 255, 256000 and 32 (MUST).
- **Surrogate pairs**: An emoji outside the Basic Multilingual Plane counts as two units, so 512 of them fill the 1024-unit description limit and 513 exceed it (MUST).
- **Whitespace-only description**: A description of only JavaScript whitespace, including U+FEFF and the line separators U+2028 and U+2029, is blank; U+0085 is not whitespace and makes a description non-blank (MUST).
- **Path segments**: A whole segment equal to `..` or `.`, or an empty segment, is rejected; `a..b.md`, `.hidden` and `...` are valid. A trailing `/` and a doubled `//` produce an empty segment and are rejected (MUST). The paths `a/..` and `a/.` are rejected. A combining mark after a dot (`.` U+0301 `/x`) makes the segment something other than `.`, so it is accepted, while `a/./` U+0301 `b` still has a `.` segment and is rejected.
- **Absolute paths**: Only a leading `/` marks a path absolute; a Windows drive prefix such as `C:` is accepted unless it also contains a backslash.
- **Multiple problems**: Each function reports only the first failing rule in its fixed order and does not collect every problem (MUST).
- **Duplicate paths**: The first path found to repeat is named in the reason, and the set is scanned in array order (MUST).
- **Combining mark after a separator**: A combining mark such as U+0301 right after `-`, `/` or `\` joins the separator into one Swift `Character`, which hides it from `hasPrefix`, `contains` and `split`. The hyphen split, the leading-slash test, the backslash test, the `/` split and the `..` comparison therefore run on UTF-16 units, as the hub does (MUST): `/` U+0301 `etc/passwd`, `../` U+0301 `x`, `a/../` U+0301 `b` and `a\` U+0301 `b` are rejected, while `a/` U+0301 `b.md` and `..` U+0301 `/x` (whose first segment is not `..`) are accepted. The golden set checks each case (vectors 031 and 032).
- **Canonically equivalent paths**: Path equality in the file set compares UTF-16 code units, like the hub, and the golden set checks it with a precomposed and a decomposed `é` path (vector 030).
- **Concurrent access**: Not applicable: the functions are pure and share no state, and the type is a caseless enum with only constants.
- **Error states**: Not applicable: no function throws; the failure channel is the returned reason string.
- **Offline / disconnected state**: Not applicable: the functions perform no I/O.
- **Cancellation and timeouts**: Not applicable: every function is synchronous and runs in time linear in its input.

## Configuration

| Option | Type | Default | Description |
|--------|------|---------|-------------|
| `nameMax` | `Int` | 64 | Longest skill name, in UTF-16 units; the hub's `SKILL_NAME_MAX`. |
| `descriptionMax` | `Int` | 1024 | Longest description; `SKILL_DESCRIPTION_MAX`. |
| `bodyMax` | `Int` | 100000 | Longest body; `SKILL_BODY_MAX`. |
| `filePathMax` | `Int` | 255 | Longest file path; `SKILL_FILE_PATH_MAX`. |
| `fileContentMax` | `Int` | 256000 | Longest file content; `SKILL_FILE_CONTENT_MAX`. |
| `filesMax` | `Int` | 32 | Most files per skill; `SKILL_FILES_MAX`. |

The constants are `static let`, so a caller cannot change them. The component reads no environment variable and no settings key and has no injected dependency.

## Deep Linking

Not applicable: The component defines no URL scheme, route or navigation destination.

## Localization

The reason strings (`name is required`, `path must be relative` and the rest) are hardcoded English text returned to the caller; the source passes none of them through a localization table, and they are developer-facing diagnostics that mirror the hub's own English messages. A caller that shows one to a user is responsible for localizing it, and a port must keep the English text identical where it compares reasons against the hub.

## Accessibility Options

Not applicable: The component presents no UI.

## Feature Flags

Not applicable: The source contains no feature-flag reference.

## Analytics

Not applicable: The source contains no analytics call.

## Privacy

- **Data handled**: Only the skill text its caller passes in (name, description, body, paths, content), which it inspects and does not keep.
- **Storage**: None; it persists nothing.
- **Transmission**: None; it performs no network access.
- **Retention**: None; a reason string that embeds a path (`path <the path> appears twice`) lives only as long as the caller holds it.

## Logging

Not applicable: The source calls no logging API.

## Platform Notes

- **SwiftUI**: The component imports only `Foundation` and has no SwiftUI dependency. Source: `packages/apple/AgenticDeveloperHubSDK/Core/Text/SkillValidator.swift`, tested by `Tests/AgenticDeveloperHubSDKCoreTests/Text/SkillValidatorTests.swift` against `Fixtures/skill-validation.json`. A form can call a `…Problem` function from a binding to show the reason beside a field, since each returns `nil` or a string.
- **Compose**: An `object SkillValidator` with `const val` limits and functions returning `String?`. `String.length` already counts UTF-16 units, so it matches the hub directly. Use the explicit JavaScript whitespace set instead of `isBlank()` or `trim()`, which follow Unicode `White_Space` and differ on U+FEFF and U+0085. Split paths with `split('/')` on code units.
- **React/Web**: The TypeScript twin is the hub's `lib/skills/validation.ts`, which uses `String.length`, `trim()`, a `/^[a-z0-9]+(-[a-z0-9]+)*$/` pattern and a `Set<string>` for duplicates. A browser port can reuse it and the same golden set through a JSON import in the test runner.
- **AppKit / UIKit**: Identical to the SwiftUI note for the validator itself. A `NSTextField` delegate or a `UITextField` editing-changed action calls the function and shows its reason; the component has no view of its own.
- **WinUI 3**: A `static class SkillValidator` of `const int` limits and static methods returning `string?` (nullable reference types). .NET `string.Length` counts UTF-16 units, matching the hub. `string.Trim()` strips Unicode `White_Space` and does not strip U+FEFF but does strip U+0085, so write the ECMAScript set as a `char` lookup. Use a `Regex` of `^[a-z0-9]+(-[a-z0-9]+)*$` with `RegexOptions.ECMAScript` (or ASCII ranges) so digits and letters stay ASCII. Use `path.Split('/')` and a `HashSet<string>` with `StringComparer.Ordinal`, which compares code units like the hub and the Swift source. In a XAML form, surface the reason through `INotifyDataErrorInfo` or an `InfoBar`; run the golden set with MSTest or xUnit and `System.Text.Json`, expanding the repeat specs in the test as the Swift test does.

## Reference Implementations

| Platform | Location | Conformance |
|----------|----------|-------------|
| apple | `packages/apple/AgenticDeveloperHubSDK/Core/Text/SkillValidator.swift` | confirmed (1.0.4) |

## Design Decisions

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

## Compliance

| Check | Status | Category |
|-------|--------|----------|
| should-separate-ui-logic-and-data ([adc.principle.separation-of-concerns](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/1357be12-5a58-4143-a570-849c114770c5)) | passed | Best Practices |
| must-unit-test-business-logic ([adc.guideline.implementing.testing.testing](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/42220186-4305-45cd-8e7d-a8d1172b6fbd)) | passed | Best Practices |
| should-validate-sanitize-escape-in-order ([adc.guideline.implementing.security.input-validation](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/4ca8a3d5-cdcc-4f74-a2ec-3a198608b419)) | passed | Security |
| must-support-full-unicode ([adc.guideline.implementing.internationalization.localization](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/57cbdb9d-4cf7-4a39-bdd8-99d28be983ca)) | passed | Internationalization |

should-separate-ui-logic-and-data passes: the enum only decides validity; where the values come from, what happens to a rejected write and how a reason is shown belong to the caller, and the hub stays the authority. must-unit-test-business-logic passes: `SkillValidatorTests` runs every golden-set vector for all six functions, and the backend test runs the same file; the whitespace-set and check-order vectors (010, 026 to 029) are derived from the source and are not in the golden set. should-validate-sanitize-escape-in-order passes: the path rules reject a leading slash, a backslash and a `..` segment, found by UTF-16 unit so a combining mark after the separator cannot hide it, and the name rule admits only ASCII letters, digits and hyphens. The golden set holds a combining-mark vector for each path separator check (vector 031), which the earlier `Character`-level checks failed. adh-daemon's `MirrorServer` applies the rules to an offline skill write before staging it; the generic sync push does not, so the hub's push hooks remain the guard for any other path. must-support-full-unicode passes: lengths, separators and file-set path equality all use UTF-16 units to match the hub, and the golden set checks canonically equivalent paths (vector 030) and combining marks after `-`, `/` and `\` (vectors 031 and 032).

## Change History

| Version | Date | Author | Summary |
|---------|------|--------|---------|
| 1.0.5 | 2027-01-01 | Mike Fullerton | Compliance cites guideline rules in place of the retired compliance checks |
| 1.0.4 | 2026-12-01 | Mike Fullerton | Vector 013's nested path moves from a docs folder to notes/guide.md, so the repo's doc-link guard no longer reads test data as a dangling citation; the rule it exercises is unchanged. |
| 1.0.3 | 2026-11-29 | Mike Fullerton | File paths refuse an empty segment (a//b, a trailing /) and a . segment, matching adhbackend f9d3df71 (path-no-empty-segment, path-no-dot-segment, vectors 033 to 035); path-order and separator-unit extended. |
| 1.0.2 | 2026-11-29 | Mike Fullerton | Separators are found by UTF-16 unit (separator-unit requirement, vectors 031 and 032); the overview says the validator is applied in adh-daemon's MirrorServer before staging, not on every push; unicode-support passed. |
| 1.0.1 | 2026-11-29 | Mike Fullerton | Path equality in the file set compares UTF-16 code units, matching the hub; path-equality-parity resolved and vector 030 added. |
| 1.0.0 | 2026-11-29 | Mike Fullerton | Initial creation |
