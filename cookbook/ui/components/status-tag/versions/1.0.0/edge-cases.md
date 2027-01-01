
- **Empty status.** With `status=""` the element still renders the dot inside a padded pill, with no text. The component does not guard against it (MUST NOT be relied on for hiding the tag).
- **Long status.** Because `whitespace-nowrap` is set, a long status word does not wrap and can overflow a narrow container; the component sets no `max-width` or truncation.
- **Unknown tone.** `tone` is typed to the family `Tone`. A value outside it (possible from untyped code) matches no variant entry, so the tag gets the base classes and no tone color, while `data-tone` still carries the given value. The dot, filled with `bg-current`, then takes the inherited text color.
- **Tone `undefined`.** An explicit `undefined` falls back to `neutral` through the default parameter, so `data-tone` reads `neutral`.
- **Consumer overrides.** `className` is merged through `cn()`, so a consumer class that conflicts with a base class replaces it rather than being appended beside it.
- **Extra props.** The component accepts only `status`, `tone` and `className`; props such as `id` or `title` are not part of `StatusTagProps` and are not spread onto the element.
- **Concurrent access.** Not applicable: the component is a pure function of its props with no shared state.
- **Error and offline states.** Not applicable: the component performs no network, storage or other I/O.

