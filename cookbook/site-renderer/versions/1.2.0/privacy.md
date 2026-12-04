
- **Data collected**: None. The renderer collects no telemetry; it draws the data it is given.
- **Storage**: Not applicable. Nothing is stored; data lives in the host's props or the feed's state.
- **Transmission**: The root entry transmits nothing. A file or image the page shows is loaded by the browser from the URL in `files` or an `https:` URL the document names, and a link the user follows leaves the page. LiveSite's feed is the data layer's own request.
- **Retention**: Not applicable. The package keeps nothing between renders.
- **Note**: The sinks limit what a document or pushed data can make the page do: links to `https:`, `http:`, `mailto:`, a `/path`, `#fragment` or `?query`; files to `https:` or `/files/<name>`; markdown with no raw HTML and safe link destinations.

