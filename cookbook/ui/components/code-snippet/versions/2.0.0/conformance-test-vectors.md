
Tests sit beside the component in `packages/web/packages/ui/src/__tests__/site-elements-a.test.tsx` (the `CodeSnippet` describe block). Vectors 001, 002 and 003 are drawn from its two tests; the others, including 004, are derived from the source.

| ID | Requirements | Input | Expected |
|----|-------------|-------|----------|
| code-snippet-001 | renders-code-verbatim, copy-button-present | `code="adh sites data put <run> /progress"`, `language="bash"` (test "renders the code as text in a pre/code with a language label and copy button") | `pre > code` text equals the code string exactly; a button named `Copy code` exists |
| code-snippet-002 | language-label-shown | same input | the element with `data-slot="code-snippet-language"` has text `bash` |
| code-snippet-003 | language-label-omitted | `code="x"`, no `language` (test "omits the language label when none is given") | no element with `data-slot="code-snippet-language"` |
| code-snippet-004 | language-label-omitted | `code="x"`, `language=""` | no element with `data-slot="code-snippet-language"` |
| code-snippet-005 | marks-slot | any render | the outer `div` has `data-slot="code-snippet"` |
| code-snippet-006 | preserves-whitespace, no-line-wrap | `code="a\n  b"` | the `code` element has class `whitespace-pre` and its text is `a`, a newline, two spaces, `b` |
| code-snippet-007 | scrolls-horizontally, reserves-overlay-space | any render | the `pre` has classes `overflow-x-auto` and `pr-24` |
| code-snippet-008 | copy-copies-code | clipboard write stubbed; `code="npm test"`; click `Copy code` | the stub is called once with `npm test` |
| code-snippet-009 | empty-code-copies-nothing | clipboard write stubbed; `code=""`; click `Copy code` | the stub is not called |
| code-snippet-010 | merges-classname | `className="mt-4"` | the outer `div` class contains `mt-4` and `border-apt-border` |
| code-snippet-011 | no-highlighting | `code="const x = 1"` | the `code` element contains one text node and no child elements |
| code-snippet-012 | language-label-uppercase, language-not-used-elsewhere | `language="bash"` then `language="python"`, same `code` | the label text is the given value with class `uppercase`; the `pre` markup and the copied text are identical in both renders |
| code-snippet-013 | label-before-button, copy-overlay-position | `language="bash"` | in the overlay row (`absolute right-2 top-2`) the label `span` precedes the button |
| code-snippet-014 | copy-reads-current-code | render with `code="one"`, rerender with `code="two"`, click `Copy code` | the stub is called with `two` |
| code-snippet-015 | wraps-when-asked, never-widens-container | `code="adh sites data put …"`, `wrap` | the `pre` has `whitespace-pre-wrap` and not `overflow-x-auto`; the `code` has `whitespace-pre-wrap`; the outer `div` has `min-w-0` |
