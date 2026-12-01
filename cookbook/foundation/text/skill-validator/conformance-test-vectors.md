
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

