
The tests sit in `packages/web/packages/ui/src/__tests__/site-elements-a.test.tsx`, in the `StatusTag` describe block. They assert Tailwind class names because, per that file's header comment, jsdom cannot resolve utilities into computed styles. Vectors status-tag-001 to status-tag-003 and status-tag-006 to status-tag-009 are those tests; the others are derived from the source class strings.

| ID | Requirements | Input | Expected |
|----|-------------|-------|----------|
| status-tag-001 | renders-span, marks-slot, shows-status, leading-dot, dot-shape, dot-color | test "renders the status with a leading dot": `<StatusTag status="running" tone="accent" />` | the `data-slot="status-tag"` element has text `running`, and its first child has classes `rounded-full` and `bg-current` |
| status-tag-002 | default-neutral, neutral-tone | test "defaults to the neutral tone": `<StatusTag status="queued" />` | class contains `border-apt-border` and `text-apt-text-muted` |
| status-tag-003 | accent-tone | test "paints each tone": `tone="accent"` | class contains `text-apt-gold-bright` |
| status-tag-004 | accent-tone | `tone="accent"` | class contains `border-apt-gold` and `bg-apt-gold/10` |
| status-tag-005 | marks-tone | `<StatusTag status="s" />` and `<StatusTag status="s" tone="error" />` | `data-tone` is `neutral` on the first and `error` on the second |
| status-tag-006 | success-tone | test "paints each tone": `tone="success"` | class contains `text-apt-green` |
| status-tag-007 | orange-tone | test "paints each tone": `tone="orange"` | class contains `text-apt-orange` |
| status-tag-008 | error-tone | test "paints each tone": `tone="error"` | class contains `text-apt-red` |
| status-tag-009 | blue-tone, muted-tone | test "paints each tone": `tone="blue"` and `tone="muted"` | classes contain `text-apt-blue` and `text-apt-text-dim` respectively |
| status-tag-010 | dot-hidden | render `<StatusTag status="s" />` | the first child has the `aria-hidden` attribute |
| status-tag-011 | merges-classname | `className="ml-2"` | class contains `ml-2` and the neutral tone classes |
| status-tag-012 | pill-shape, hairline-border, no-wrap, inline-flex-layout | any render | class contains `rounded-full`, `border`, `whitespace-nowrap`, `inline-flex` |
| status-tag-013 | exports-variants | `statusTagVariants({ tone: "error" })` | returns a string containing `border-apt-red` |

