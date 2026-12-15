
- **one-item-per-installed-helper**: The menu MUST hold one item per installed helper (suite-helper-launching's installed-helpers), in the definition's order; a helper the bundle lacks MUST have no item.
- **item-title-and-icon**: Each item's title MUST be the helper's display name (`CFBundleDisplayName`, else `CFBundleName`, else its name) and its image the helper's icon (the workspace icon of its URL) at 16 by 16 points.
- **item-launches**: Choosing an item MUST launch that helper by suite-helper-launching's launch, so an item for a running helper starts no second copy.
- **item-identifier**: Each item's accessibility identifier MUST be `menu.applications.<slug>`, the slug the helper's name lower-cased with each run of other characters than letters and digits a hyphen (`SampleHelper` is `samplehelper`, `ADCode` is `adcode`).
- **quit-all-item**: After the helper items and a separator the menu MUST hold `Quit All Applications`, identifier `menu.applications.quit-all-applications`, which quits the running helpers and not the host.
- **quit-all-enabled**: Quit All Applications MUST be enabled only while at least one helper runs; choosing it with none running does nothing.
- **no-helpers**: A host with no installed helper MUST still show the menu with only Quit All Applications (disabled).
