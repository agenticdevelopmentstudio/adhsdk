
- **status-role**: The component MUST render its root container with the `status` role.
- **status-label**: The component MUST set the root container's accessible name to the `label` prop, verbatim.
- **header-bar**: The component MUST render exactly one header placeholder as the first child of the root: 16px tall and one third of the container's width.
- **row-count**: The component MUST render exactly `rows` row placeholders after the header placeholder.
- **default-rows**: The component MUST render 5 row placeholders when `rows` is not provided.
- **row-shape**: Each row placeholder MUST be 28px tall and span the container's full width.
- **placeholder-pulse**: Every placeholder (the header and each row) MUST be a Skeleton primitive, so each pulses.
- **row-gap**: The component MUST stack the header and the rows in a single column with an 8px gap between consecutive placeholders.
- **bordered-box**: The component MUST draw the column inside a box with a 1px border in the neutral border color, a large corner radius (8px) and 12px padding on every side.
- **class-merge**: The component MUST merge the `className` prop into the root container's classes, so a caller can size or place the box.
- **no-interaction**: The component MUST NOT contain any focusable or interactive element.

