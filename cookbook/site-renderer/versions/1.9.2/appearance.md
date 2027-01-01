
The renderer owns the page frame, the placeholder and the LiveSite states; each element's own look comes from the shared `@adh-sdk/ui` components its adapter wraps. Classes are the Tailwind utilities of the package's token set (`apt-*`).

- **Page scope container**: a `div` with `data-site-scope="<scopeId>"`, `flex flex-col gap-4 text-apt-text`, plus the caller's `className`.
- **Theme style**: a scoped `<style>` from `ThemeStyle`, rendered only for a known `themeKey`, as a sibling before the container.
- **Placeholder**: `rounded-lg border border-dashed border-apt-border px-3 py-2 text-xs text-apt-text-muted`; text `<name>: <reason>`.
- **LiveSite loading skeleton**: `flex flex-col gap-3`; blocks `h-7 w-1/3`, `h-4 w-2/3`, `h-24 w-full`, `h-24 w-full`.
- **LiveSite note**: a `p` with `m-0 text-sm`; `text-apt-text-muted`, or `text-apt-red` for the error note.
- **Adapters, text group**: `title` is an `h1` (`1.4rem`, bold); `subtitle` and `description` are muted paragraphs; `heading` is an `h2`, `h3` or `h4` with a bottom border; `markdown`, `callout`, `code`, `list` and `divider` wrap the shared Callout, CodeSnippet and Separator components or plain `ul`, `ol`.
- **Adapters, media group**: `image` wraps ImageFigure; `file-link` is a bordered row with a file icon, label, optional detail and an outline `Download` button; `link-list` wraps LinkList with an optional section label; `file-list` is an optional section label over a LinkList of file rows, each the file's name as the link with its size muted under it.
- **Adapters, data group**: `stat-tile` is a bordered tile (uppercase label, `1.35rem` bold value, dim detail); `table`, `key-value`, `badge`, `timeline` and `chart` wrap DataTable, KeyValueList, Badge, EventTimeline and SimpleChart.
- **Adapters, status group**: `progress-bar` shows a count and a percent over a Progress bar that turns green when complete; `checklist` and `phase-card` show one glyph per status (done, active, failed, pending, skipped); `status-pill`, `log-stream`, `steps` and `alert` wrap StatusTag, LogTail, StepTrack and Alert.
- **Adapters, layout group**: `card`, `section`, `columns` and `accordion` are containers that draw their children through the walk; `footer` is not a container (the catalog gives it no children) and draws its text and links.

