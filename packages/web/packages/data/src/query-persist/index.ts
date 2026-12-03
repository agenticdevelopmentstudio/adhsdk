// @adh-sdk/data/query-persist: the public persistence API of the toolkit's query cache, and its
// constants, from a module WITHOUT "use client".
//
// `@adh-sdk/data/query` is a "use client" module, so a Next.js server component that imports a
// value from it gets a client reference, not the value: `PERSIST_MAX_AGE` is not a number there and
// `configureQueryPersistence` cannot be called. Import these from here instead, on either side of
// the boundary. `@adh-sdk/data/query` still re-exports every one of them, for existing callers.
//
// `configureQueryPersistence` only takes effect in the BROWSER (it does nothing on the server, where
// there is no device store and no toolkit client), so call it from client code — a client
// component's module scope or an effect — not from a server component's render.
//
// ONE module state: this entry and `@adh-sdk/data/query` both resolve `../query/persist`, which the
// build puts in a chunk the two share, so a call through either reaches the same persistence.
// The binding functions (`attachQueryPersistence`, `changeQueryPersistenceSubject`) are not here:
// only the module that mints the client calls them.
export {
  configureQueryPersistence,
  isQueryPersistenceConfigured,
  shouldPersistQuery,
  isPersistedQueryKey,
  TOOLKIT_CACHE_SCHEMA,
  QUERY_CACHE_STORE_NAME,
  PERSIST_MAX_AGE,
  PERSISTED_QUERY_PREFIXES,
  NEVER_PERSISTED_QUERY_PREFIXES,
  RESOURCE_CACHE_KEY_DENYLIST,
  type QueryPersistenceOptions,
} from "../query/persist";
