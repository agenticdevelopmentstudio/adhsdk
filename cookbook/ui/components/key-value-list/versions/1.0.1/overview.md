
The shared `KeyValueList` in `@adh-sdk/ui`: a read-only list of label and value pairs, drawn as a two-column grid. Per the source comment it "follows the Key/value card in the ADH Sites elements mockup" (`.kv` in `elements.html`): a `dl` grid whose key column is "sized to its widest key and muted", with the value column "taking the rest".

It takes an `items` array of `KeyValueItem` objects, each with a `key` and a `value`, both typed `ReactNode`, so a pair may hold plain text, numbers or rich content. An optional `className` is merged onto the root. The component is stateless and presentational. In the repo, the ADH Sites renderer's `key-value` element adapter builds the `items` array from either an object of scalars or a list of label and value pairs, then renders this component.

