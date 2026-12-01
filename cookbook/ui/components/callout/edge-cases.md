
- **No title and no children.** The component MUST still render the box and icon; the text column is an empty `div`. The source does not guard against an empty callout.
- **Falsy title or body.** `title` and `children` are tested by truthiness, so an empty string, `0`, `false` and `null` render no element. A numeric `0` is therefore dropped rather than shown. The component MUST behave this way.
- **Unknown tone.** `tone` is typed to the three keys. A value outside them (possible from untyped code) makes the `CALLOUT_ICON[tone]` lookup return `undefined` and the destructuring throws a `TypeError` at render. The class builder alone would give the base classes with no tone color; the component does not reach that point.
- **Tone `undefined`.** An explicit `undefined` falls back to `info` through the destructuring default (and `defaultVariants` in `calloutVariants`).
- **Long text.** The text column has `min-w-0`, so long content shrinks and wraps inside the box instead of widening it; an unbroken string longer than the column is not truncated or broken by the component, so it may overflow.
- **Consumer overrides.** `className` goes through `cn()` after the variant classes, so a conflicting consumer class is merged by `cn()` rather than simply appended. A consumer MAY change the tone colors this way.
- **Rich content.** `title` and `children` are `ReactNode`, so they accept elements, fragments and arrays; the component does not escape or restyle them beyond the wrapper classes.
- **Concurrent access.** Not applicable: Callout is a pure render function with no shared or mutable state.
- **Error states and offline.** Not applicable: Callout calls no network, storage or other dependency; its only failure mode is the unknown-tone case above.

