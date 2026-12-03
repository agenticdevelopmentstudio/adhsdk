
A workspace page used to load as a waterfall: the workspace list, the user's preferences, the default ecosystem, the hub-data ecosystem, then the default ecosystem's features, their availability and the catalog. The backend route `GET /v1/workspaces/{slug}/bootstrap` answers all of them at once. This component is the client for that route. It has three parts:

- the **wire types** (`WorkspaceBootstrapRowWire`, `WorkspaceBootstrapWire`), written by hand and held to the backend spec by a type-level test in the API types package, because the data package may not import that package;
- the **mapped types** (`WorkspaceBootstrapRow`, `WorkspaceBootstrap`) a caller reads;
- two functions: `toWorkspaceBootstrap`, a pure mapping from the wire body to the mapped shape, and `fetchWorkspaceBootstrap`, one authenticated GET that applies it.

Each mapped field corresponds to the query a hook already reads, so a caller can seed those query caches from one bootstrap and the hooks never ask. The component itself seeds nothing: it holds no cache, no state and no subscription. The cache keys it is meant to line up with are built by `ecosystemFeatureKeys`, `workspaceDefaultEcosystemKey` and `workspaceHubEcosystemKey`, which belong to other modules. The case mapping is the shared `fromV1` helper ([adhsdk.ingredient.data.services.v1-case](cookbook:92720f75-89b0-484f-8c0c-403fadc40179)) and the request is the shared `authedJson` ([adhsdk.ingredient.data.services.auth.auth-client](cookbook:3ea9329e-5acc-4c43-b5ce-bb8c50570104)). It has no visual surface.

