// @adh-sdk/data/support: consented support access (phase 7). The person a grant is over approves,
// denies, revokes and reads the log; a product admin asks and reads through the viewer; the
// emailed link acts with its token alone. The operator's side calls admin routes, so it is in
// @adh-sdk/adh-admin-api's `./support`, built on the types and helpers exported here.
// Hand-written wire types, as every client in this package (see ../sets/wire.ts).
export * from "./wire";
export * from "./grants";
