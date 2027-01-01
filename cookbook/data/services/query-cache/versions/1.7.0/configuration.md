
| Option | Type | Default | Description |
|--------|------|---------|-------------|
| The resource-cache retention constant | exported constant | `1,800,000` ms (30 min) | Retention time every query entry under a long-retention key prefix uses, pinned by the cache-client factory |
| The long-retention key prefixes | list of cache-key prefixes, fixed in the cache-client factory | `resource-list`, `resource-item` | The key prefixes whose entries are pinned to the retention constant; these are the keys the resource-data component writes, and a host with different resource key names changes this list rather than the requirement |
| The default staleness window | exported constant, used by the cache-client factory | `300,000` ms (5 min) | Client-wide default staleness for every query built on this client |
| The default retry count | hardcoded in the cache-client factory | `1` | Client-wide default retry count for every query built on this client |
| The mounted subtree | required prop of the cache provider component | none (required) | Subtree the provider mounts its underlying cache-provider wrapper around |
| The test client | optional prop of the cache provider component, for tests only | the browser singleton | A client to hand down instead of the singleton, so a test gets an isolated cache without the library's own provider |

None of these values is exposed through a caller-facing setter (no
configuration function exists in this component, unlike the [adhsdk.ingredient.data.services.resource-data](cookbook:ec6e6ca5-8780-4ce2-8b3a-087adc50ed35)
ingredient's own configuration entry point); changing any of them requires
editing the source module itself.


### Persistence

| Option | Type | Default | Description |
|--------|------|---------|-------------|
| The host's buster | required field of the persistence configuration entry point | none | The host's release; a change empties every device's persisted cache |
| The cache-schema number | exported constant | `1` | The toolkit's half of the buster; raised when a persisted key's or value's shape changes |
| The store name | exported constant | `adh-query-cache` | The device store (database and object store) the entries live in |
| The maximum age | exported constant | `86,400,000` ms (24 h) | Oldest entry restore accepts, and the retention pinned on persisted prefixes other than the resource-data ones |
| The write throttle | fixed | `1,000` ms | At most one write per second |
| The persisted prefixes | exported list | see Platform Notes | Query-key first elements that may be persisted |
| The never-persisted prefixes | exported list | see Platform Notes | First elements never persisted, checked before the allowlist |
| The resource cache-key denylist | exported list of patterns | see Platform Notes | Resource cache keys never persisted |
