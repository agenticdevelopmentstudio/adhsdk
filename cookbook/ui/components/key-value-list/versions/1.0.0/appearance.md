
- **Corner radius**: None. The list draws no box, so it has no corners.
- **Padding**: None on the root or on either cell. All spacing comes from the grid gaps.
- **Font**: Inherited family and weight; size 0.8rem on the root, inherited by both cells.
- **Background**: None; the root and cells are transparent.
- **Foreground/Text**: Keys use `apt-text-muted`; values use `apt-text`. Both are Tailwind color tokens from the `apt` theme, whose concrete values are defined outside this file.
- **Border**: None.
- **Shadow**: None.
- **Min/Max size**: No explicit constraints. The key column is as wide as the widest key; the value column has a minimum of 0 and takes the remaining width. The root is a block-level grid, so it spans its container.
- **Spacing**: 18px between the key and value columns, 4px between pairs. Margins on the root and on each `dd` are 0.

