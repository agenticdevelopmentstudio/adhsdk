
- **Data collected**: None. The client collects nothing of its own; a file a manager uploads is sent where the manager chose to put it.
- **Storage**: The reads are held in memory in the toolkit's react-query cache, keyed by tenant; nothing is written to storage by this client.
- **Transmission**: Every call but the upload's PUT is an authenticated request to the backend's Sites routes through `authedJson` or `authedRequest`, with `cache: "no-store"` so no response is kept by the browser's HTTP cache. The PUT goes straight to the storage origin's presigned URL with no credentials and no bearer token: the URL's own signature authorises that one object, and only the content type it was signed for is sent. A listed file's `url` is a presigned GET that lives 15 minutes.
- **Retention**: Not applicable. Deleting a site, a data document or a file is the backend's act; the client only asks for it.

