
- **Data collected**: None by this module. The wake carries change kinds and ecosystem ids only, never rows.
- **Storage**: None. The module holds a count of open watches and no data; the keys it invalidates and pins live in the query client.
- **Transmission**: One long-lived authenticated GET stream per watch. The shared stream helper puts the access token on the query string as `access_token`, because `EventSource` cannot set an Authorization header; this module passes it nothing and never reads the token.
- **Retention**: None in this module; the cache retention of the keys it invalidates is the query client's policy.

