
- **title**: Component MUST render the required `title` prop in a centered layout, and MUST declare `title` as a required, non-optional prop, rejecting a missing value at the type level rather than leaving the runtime behavior undefined.
- **dashed-border**: Component MUST display a dashed border around the container.
- **optional-icon**: Component MUST render the `icon` prop when provided, positioned above the title, and MUST NOT render the icon wrapper when `icon` is absent.
- **icon-size**: When `icon` is an SVG element, the icon wrapper MUST constrain it to 24×24px (6×6 units). Other node types (such as an `<img>`) are not sized by the wrapper.
- **optional-description**: Component MUST render the `description` prop when provided, positioned below the title, and MUST NOT render the description wrapper when `description` is absent.
- **optional-action**: Component MUST render the `action` prop when provided, positioned below the description, and MUST NOT render the action wrapper when `action` is absent.
- **classname**: Component MUST accept and apply a `className` prop for custom styling via class composition.
- **centered-content**: Component MUST center all content both horizontally and vertically within the container.
- **minimum-height**: Component MUST enforce a minimum height of 160 pixels.

### Waiting states: what the copy says

These rules govern the words a caller passes, not the component's drawing. A waiting state is an empty state shown because data has not arrived yet (a site with nothing pushed to it, a feature that is not turned on, a list nobody has added to).

- **say-what-is-missing**: An empty state for missing data MUST say what is missing in the reader's words, named for what the reader sees or will see ("Page text", "Links", "Attached file"), not for how it is stored.
- **say-how-to-supply-it**: When the reader can supply what is missing, the empty state MUST say how, in its `description` or `action`: the command to run (copyable), the place to go, or the button to press. When someone else supplies it, it MUST say who ("An admin turns Sites on in Ecosystems") and, where the reader can reach that place, link to it.
- **audience-aware-copy**: A waiting state MUST be written for its audience. A reader who cannot supply the data MUST NOT be shown instructions for supplying it: a visitor to a page with nothing published sees one line ("Nothing has been published here yet"), and a part with no data is not drawn.
- **no-internal-names**: An empty state MUST NOT print an internal type name, schema key, element type, enum value, id or code path (e.g. `heroText`, `site_data`, `LinkListElement`). Where a technical value is what the reader needs (a slug in a command), it appears inside the copyable command, not as the label.
- **empty-in-place**: Once some of a view's data has arrived, each part still empty MUST show its own waiting state in its place, not one banner for the whole view.
- **error-retry**: An empty state shown for a failed read MUST say what could not be loaded and offer "Try again"; one shown because the thing is gone MUST offer the way back (e.g. "Back to Sites").
