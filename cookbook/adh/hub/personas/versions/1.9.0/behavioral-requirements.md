
### Data shapes

- **persona-data-source-protocol**: the persona data source contract MUST expose operations to
  list personas, get one by id, create, update, delete, and list available services.
- **persona-value-shape**: a persona record MUST carry every field of a persona row: `id`, `slug`,
  `name`, `description`, `visibility`, `model`, `serviceId`, `appId`, `avatarAttachmentId`,
  `modelPrompt`, `voice`, `character`, `examples`, `cannedChat` (opaque JSON), `chatStatus` (opaque
  JSON), `createdAt`, `updatedAt`, `ownedEcosystemId`, `corpusEcosystemId`, and the profile switches
  (#requirements/profile-switches-shape).
- **persona-body-projection**: deriving a persona's create/update payload from its full record
  MUST use exactly `slug, name, description, modelPrompt, voice, character, examples,
  avatarAttachmentId, serviceId, model, visibility, cannedChat, chatStatus` — the same fields both
  implementations send — with, on the web, the profile switches, and MUST exclude the server-owned fields `id`, `createdAt`, `updatedAt`,
  `ownedEcosystemId`, `corpusEcosystemId`.
- **persona-decode-tolerates-unknown-fields**: decoding a persona record from a payload that
  carries fields the record does not declare (e.g. `userId`, `ownerKind`, `ownerId`) MUST succeed
  and MUST silently drop those fields — a deliberate, lossy projection onto the subset this domain
  needs, not a decoding failure.
- **persona-service-shape**: a persona service record MUST carry `id`, `name`, `providerKind`,
  `baseUrl`, `connectStatus`, and a list of service-model records; a service-model record MUST
  carry `id` and an optional `displayName`. A service-model record also carries availability,
  specified under Services and model availability below.
- **canned-chat-and-chat-status-are-opaque-json**: a persona's `cannedChat` and `chatStatus`
  fields MUST be treated as opaque JSON values whose equality comparison treats an integer and an
  equal-valued floating-point number as the same value, so round-tripped data is never seen as
  changed when it is not. One implementation MAY pass this tree through untouched, without
  parsing, validating, or resolving its shape (see Chat status resolution below, which does parse
  and resolve it on another implementation) — the two need not share an internal representation.

### The profile of a persona

- **profile-switches-shape**: a persona record MUST carry a boolean for each part of its profile, `showDescription`,
  `showAvatar`, `showPrompt`, `showVoice`, `showCharacter`, `showExamples`, `showModel`, `showChat` and
  `showStatistics`, and `showPrivateProfile`, whether a private persona has a public profile. A new persona has
  every part on and `showPrivateProfile` off, the backend's column defaults, and a record from a backend that
  sends none MUST be read as that.
- **profile-switches-saved-as-fields**: the switches MUST be draft fields like any other: described once in the
  field table, armed by the editor's dirty check, sent in the create/update payload as they are, off included,
  and read back from what the backend stored. An implementation that does not offer them MUST leave them out of
  its payload, which leaves them as they are stored; it MUST NOT send null.
- **profile-topic**: the web editor MUST have a Profile topic, after Identity, with one switch for each part,
  in the order of the profile, each with its name and a line that says what showing or hiding it does. The
  lines for the prompt and for the provider and model MUST say that, with either off, only the people who run
  the persona run it on a device; the line for the chat MUST say that only they can chat with it then.
- **profile-topic-says-who**: the topic MUST say who sees the profile at the persona's current visibility, that
  the name and address are always shown, and that the people who run the persona see every part.
- **private-profile-choice**: for a private persona the topic MUST also offer its two profiles, each with what
  it does: none, where its address answers as if there were no such persona, and one with only its name. It
  MUST NOT offer them at another visibility.
- **public-url-when-there-is-one**: the public URL MUST be offered for a public persona and for a private one
  with a public profile, and MUST NOT be for any other.
- **public-persona-hidden-parts**: a public persona's record MUST admit null for each part its owner hides, an
  empty `model`, `visibility` `private` with a null `createdAt`, and a `chatEnabled` that an older backend omits.
- **profile-card-not-kept**: the server-side read of a person's or an organization's card, which lists their
  personas, MUST ask the backend each time and keep no copy between requests, so that a hidden part is gone at
  the next read.

### Facet navigation

- **personas-root-level-lists-personas**: the root level MUST list every persona as one navigation
  item per persona (label = name, sublabel = slug, an icon suggesting a person) under a navigation
  level with id `"personas"`, title `"Personas"`, empty message `"No personas yet."`, and a create
  action titled `"New Persona"` that opens the persona-creation form.
- **personas-root-level-wraps-errors**: the root-level listing MUST wrap and rethrow any error
  from the underlying list operation as a wrapped domain error.
- **persona-child-resolves-by-id**: resolving a persona's child content MUST read the first path
  segment as a persona id and MUST return an empty result when no id is present.
- **persona-child-notfound-is-empty**: resolving a persona's child content MUST treat a not-found
  error from the get-by-id operation as an empty result rather than propagate it; every other
  error MUST be wrapped and rethrown.
- **persona-topics-rail-order**: with only a persona id in the path, resolving its child content
  MUST return a facet-rail level whose items are exactly the 13 declared facets, in the fixed
  order `identity, description, personality, purpose, project, knowledge, memory, abilities,
  permissions, access, demo, chatStatus, llm`, each leading to a detail form.
- **llm-facet-fetches-services**: resolving child content MUST fetch the list of available
  services only when the resolved facet id is `"llm"`; for every other facet it MUST pass an
  empty services list without fetching.
- **unsupported-facets-show-notice**: for a facet id outside the currently supported set
  (`project, knowledge, memory, abilities, permissions, access, demo, chatStatus` — 8 of the 13
  declared facets), resolving child content MUST return a detail form whose sole value, keyed
  `"notice"`, is exactly the fixed unavailable-facet message, and the facet's form specification
  MUST be absent for that facet id.
- **create-spec-defaults**: the persona-creation form MUST offer required `name` and `slug` fields
  (`slug` pattern-validated against the slug pattern), plus optional `description` and
  `modelPrompt` fields; on save it MUST build a persona payload from the entered
  `name`/`slug`/`modelPrompt`, MUST map `description` through the blank-to-nothing helper, and
  MUST hardcode `model: ""` and `visibility: "private"` regardless of any other input.
- **identity-facet-fields**: the `"identity"` facet MUST edit exactly `name` (required), `slug`
  (required, pattern-validated against the slug pattern, with the pattern's own
  validation-failure message), and `visibility` (required select over exactly `public`, `hub`,
  `private`); it MUST offer a delete action titled `"Delete persona"` whose confirmation text is
  exactly `Delete persona "<name>"? This cannot be undone.`
- **description-facet-fields**: the `"description"` facet MUST edit exactly one optional
  `description` textarea, mapped through the blank-to-nothing helper on save.
- **personality-facet-fields**: the `"personality"` facet MUST edit exactly `character`, `voice`,
  and `examples` (all optional textareas), each mapped through the blank-to-nothing helper on
  save.
- **purpose-facet-fields**: the `"purpose"` facet MUST edit exactly one optional markdown field
  keyed `modelPrompt`, and on save MUST assign the entered value directly, defaulting to `""`
  when absent (it does not route through the blank-to-nothing helper).
- **llm-facet-service-model-options**: the `"llm"` facet's `serviceId` select MUST offer `"No
  service"` plus one option per available service; its `model` select MUST offer `"Pick a service
  first"` when no service is selected or `"No model selected"` when one is, plus one option per
  that service's models (falling back to the model's own id when its display name is absent).
- **llm-facet-clears-invalid-model**: on save, the `"llm"` facet MUST clear the `model` value to
  nothing whenever the resolved `serviceId` is absent or the chosen service's models do not
  contain a model with that id — it MUST NOT persist a `model` the selected service does not
  actually offer. A persona left on somebody else's connection keeps that connection and its model.
- **foreign-connection-shown**: when the persona is on a connection that is not in the caller's list,
  the service select (the web editor's and the `"llm"` facet's) MUST show it as the current option, named
  by `serviceName` and followed by " (somebody else’s)", or by " (no longer available)" when
  `serviceState` is `unavailable`, beside the caller's own. The model select MUST show the persona's
  model. The web editor MUST say under it that the persona cannot answer and that the caller should
  choose one of their own connections when it is unavailable, and that they can keep it otherwise. Once
  the caller picks one of theirs, the option and the note MUST go.
- **facet-save-composes-full-body**: every facet's save action MUST start from the persona's full
  current payload, apply only that facet's edits, and send the entire composed payload as an
  update — fields the facet does not touch MUST ride along unchanged.
- **unknown-path-is-empty**: resolving child content MUST return an empty result for an empty
  path, for a path whose first item's id matches no persona, and for a path whose second item's
  id matches no declared facet.

### CRUD and rename semantics

- **personas-list-scoped-by-workspace**: the list operation MUST forward an optional `workspace`
  slug as a query parameter; when supplied, the result MUST be scoped to that workspace's owning
  principal rather than the caller's own creator-scoped rows.
- **persona-update-is-the-rename**: the update operation MUST send the full persona payload
  (including `slug`) on every update; a changed `slug` IS the rename — the server derives the new
  rdid and cascades it onto the handle and every descendant, and callers MUST read the new `id`
  from the echoed response rather than compute one client-side.
- **persona-by-slug-owner-lookup**: looking a persona up by slug as its owner MUST query with an
  equality filter on `slug`, take the first matching row, and MUST throw a not-found error when no
  row is returned.
- **persona-draft-narrows-visibility**: converting a persona into an editable draft MUST narrow its
  loosely-typed `visibility` string to exactly `"public" | "hub" | "private"`, defaulting any
  other stored value to `"private"`.
- **persona-fields-single-source-of-truth**: a single field table MUST describe every draft key
  exactly once, enforced by an exhaustiveness check, and deriving a blank draft or a create/update
  payload MUST derive solely from that table.
- **persona-to-body-wire-strategies**: converting a draft to a create/update payload MUST apply
  exactly the wire strategy each field declares: `"omit"` fields (e.g. `id`, `serviceName`) MUST
  NOT appear in the payload; `"trimRequired"` fields MUST be trimmed and default to `""` when
  absent; `"trimOptional"` fields MUST be trimmed and omitted entirely (never sent as `""`) when
  blank; `"raw"` fields MUST pass through untrimmed and unfiltered.
- **persona-blank-chat-status-is-independent-copy**: a blank draft MUST give `chatStatus` its own
  deep copy of the blank chat-status value, not a shared reference, so mutating one draft's rows
  MUST NOT affect another draft's.

### Demo-chat eligibility and preview

- **can-demo-chat-requires-enabled-and-line**: the demo-eligibility check MUST return `true` only
  for a well-formed object with `enabled === true`, a parsing `pacing` block (or none), and at
  least one of the keyword script or the ink script both parsing AND having a line it can actually
  say; it MUST return `false` for any other input, including non-objects, `null`, and `undefined`.
- **can-demo-chat-never-compiles-ink**: the ink check MUST test only for a non-blank `source`
  string (and an optional string `signInLine`) and MUST NOT compile or otherwise validate the ink
  script's syntax — a script with a syntax error still counts as demoable.
- **can-demo-chat-malformed-sinks-whole-config**: when either the keyword script or the ink slice
  is present but malformed, the demo-eligibility check MUST return `false` even if the other
  engine would otherwise qualify.
- **demo-preview-is-server-side-only**: the client MUST NOT implement ink replay, keyword
  matching, or escalation logic itself; the demo-preview operation MUST send the draft `source`
  and optional `signInLine`/`message`/`history`/`canEscalate` to `POST /api/persona/demo-preview`
  and MUST render only what the server returns.
- **demo-preview-history-cap-not-truncated**: callers MUST NOT truncate a `history` longer than
  the maximum preview-history length (twice the maximum preview turns = 80 entries) before
  sending — the server rejects an over-length history with a 400 rather than accepting a
  truncated one, since truncating would silently replay a different point in the script.
- **demo-preview-omitted-message-lints-and-plays-opening**: calling the demo-preview operation
  with no `message` and no `history` MUST be treated as "lint the draft and show its opening,"
  using the same call path the editor's compile check and the visitor's first turn both use.

### Chat status resolution

- **parse-chat-status-drops-not-substitutes**: parsing a chat-status configuration MUST drop a
  malformed `words` or `icons` entry rather than substituting the built-in default, and MUST
  return an empty list (not the default rows) when the author has deliberately emptied that list;
  only a `null` or non-object raw input MUST fall back to the blank chat-status value.
- **parse-chat-status-draft-preserves-incomplete-rows**: parsing a chat-status configuration for
  editing MUST preserve a half-written word pair (one of `present`/`past` blank) and an icon set
  with zero frames, and MUST NOT trim text or drop empty tags — unlike the non-editing parse,
  which drops both.
- **resolve-chat-status-words-union-icons-exclusive**: resolving a chat-status configuration for a
  given kind MUST resolve `words` as the union of rows tagged with the requested kind and untagged
  rows, but MUST resolve `icons` as the first matching set only (tagged-for-kind, else untagged,
  else the built-in fallback). This asymmetry is deliberate and MUST NOT be changed to make icons
  union the way words do.
- **resolve-chat-status-never-throws**: resolving a chat-status configuration MUST NOT throw for
  any input, including non-object raw values, and MUST always return at least one word and one
  non-empty frame set via the fallback chain through the blank chat-status value.

### Ability, may-act, and approval grants

- **persona-approvals-server-narrows-by-persona**: listing approval requests MUST forward an
  optional `personaId` filter to the server and MUST NOT re-filter the response client-side.
- **persona-may-act-grant-kind-parameterized**: granting or revoking may-act permission MUST
  accept a `kind` of `"user"` or `"team"` and MUST route through the single kind-parameterized
  endpoint.
- **persona-tools-set-autonomy-is-per-tool**: setting a tool's autonomy MUST update a single named
  tool's `autonomous` flag and MUST leave every other granted tool's autonomy untouched.
- **abilities-read-only**: with `readOnly`, or when the catalog's rows say `mayChange: false`,
  `AbilitiesPanel` MUST offer no checkbox and no autonomy switch and send no write: it lists only the
  tools the persona holds, each with its name, description and whether it is used without approval,
  says so when it holds none, and says who changes them. The persona editor opens for whoever controls
  a persona, which can be somebody who does not administer it (its maker), so the editor's panel goes
  by `mayChange`. A row with no `mayChange` comes from a backend that predates it and leaves the
  switches on.
- **may-act-read-only**: when the may-act answer says `mayChange: false`, `PermissionsPanel` MUST offer
  no may-act switch and send no may-act write: it shows each kind with Yes or No, and says who decides.
  An answer with no `mayChange` comes from a backend that predates it and leaves the switches on. The
  pending actions are not affected.
- **persona-user-tools-is-layer-two-consent**: setting a user's allowed tools MUST replace the
  calling user's full allow-list for one persona's owner-granted tools in a single write; this
  consent layer is distinct from, and downstream of, the owner-level grants managed separately.

### Services and model availability

- **services-models-come-from-the-service-row**: a screen that shows a connection's models
  (the models table and the persona editor's model select) MUST read them from the service row
  (the `models` of the service view), not from the live model route.
- **model-info-available-defaults-true**: the data client's `ModelInfo` MUST carry `available`,
  and MUST read it as `true` when the wire item omits it, so a model nobody has switched off is
  available.
- **model-info-offered-defaults-true**: `ModelInfo` MUST carry `offered`, and MUST read it as
  `true` when the wire item omits it.
- **model-bare-string-read-as-id**: a wire model item that is a bare string MUST be read as
  `{ id }` with that string as its id, and so, by the two defaults above, as available and
  offered. The data client's service-from-wire mapping (`serviceFromWire` in `personas.ts`) does
  this. An entry that is neither a string nor an object with a string `id` MUST be dropped
  (`modelsFromWire`) rather than failing the whole list.
- **model-unoffered-names-appended**: the backend appends to the service's `models`, after the
  listed models, an entry with `available: false` and `offered: false` for each model name the
  provider no longer lists but that is still switched off for the user; the client MUST keep
  these entries in the order read, and MUST keep their `available` and `offered` flags as read.
- **set-model-availability-request**: `services.setModelAvailability(id, model, available)` MUST
  send one `POST` to `/api/v1/ai_services/{id}/model_availability` (the client's `V1` prefix, the
  id URL-encoded) with the JSON body `{ model, available }`, in the same `services` client as
  `refreshModels`.
- **set-model-availability-returns-service**: `services.setModelAvailability` MUST read the
  response as the updated service through the same service-from-wire mapping the other service
  operations use, and MUST return it.
- **set-model-availability-surfaces-failures**: `services.setModelAvailability` MUST send its
  request through `authedJson`, as `refreshModels` does, and add no error handling of its own, so
  a non-ok answer (the backend's `404` for a service that is not the caller's, or `400` for a
  body that is invalid, such as a model name that is empty or over 200 characters) rejects to its caller with an error carrying
  that status.
- **data-module-stays-under-personas**: the services client MUST stay in the data module under
  `data/src/personas/`; it does not move with the provider UI.

### Web personas feature package: provider UI and model filtering

- **provider-ui-lives-in-ai-settings**: the provider (service) UI, `ServicesSection` and the
  `useUserServices` hook, MUST live in the `@adh-sdk/ai-settings` package rather than in
  `@adh-sdk/personas`; the personas package MUST depend on it. The ai-settings package's `format.ts` (the `fmtDate`
  helper) moved with the screen and is internal to ai-settings: it is not exported from that
  barrel and personas neither imports nor re-exports it. The ai-settings package is
  specified by [adhsdk.ingredient.adh.hub.ai-settings](cookbook:5fdf4ce9-cb7e-4490-a6d6-066690ef07ca).
- **personas-reexports-provider-ui**: the personas package barrel (`index.ts`) MUST re-export
  `ServicesSection`, `useUserServices` and `PERSONA_SERVICES_CACHE_KEY` from
  `@adh-sdk/ai-settings`, as the same objects, so a host that imports them from personas does not
  break. These three names are the whole list: the `ServicesSectionProps` type and
  `AiSettingsSection` are exported by ai-settings only.
- **personas-reexports-are-temporary**: those three re-exports are kept for existing hosts, which
  MAY keep importing them from personas, and are removed by a later cleanup.
- **runnable-personas-in-the-list**: `PersonasSection` MUST list, after the personas the caller
  controls, the ones they may run and do not control, from `api.personas.runnable({ workspace })`
  (`GET /v1/personas?runnable_by=me`), whose rows carry no prompt. Its key is the list's own with
  `"runnable"` added, so whatever invalidates `["personas"]` re-reads both, and the idle warmer
  warms it too. A persona in both lists opens in the editor. A link to one waits for this list
  instead of showing nothing open. Another person's own persona, shared with the caller, has no
  workspace the caller can open: the backend lists it in the caller's own, with `sharedBy` and
  `sharedByName`, and its row MUST say whose it is ("Shared by …") where the others show their slug.
- **runner-view-read-only**: opening one MUST render `RunnerPersonaView`, never `PersonaEditor`:
  Identity, Personality (character, voice, examples) and Purpose (the prompt) to read, from
  `api.personas.runnableOne(id)` (`GET /v1/personas/{id}?runnable_by=me`), read on opening, and
  Abilities, which a runner reads and does not set (`AbilitiesPanel` with `readOnly`). It MUST hold
  no draft and offer no field, no switch and no Save. While the read is pending it says so, and a failed one shows its error: neither may
  look like an empty prompt. The service, model, memory and demo script are not on either answer.
- **personas-section-imports-from-ai-settings**: `PersonasSection` MUST import the services hook
  and `PERSONA_SERVICES_CACHE_KEY` from `@adh-sdk/ai-settings`, not from a file of its own, and
  MUST pass the hook's rows to `PersonaEditor` as its `services` prop; the editor itself does not
  call the hook.
- **services-cache-key-unchanged**: `PERSONA_SERVICES_CACHE_KEY` MUST keep its name and its
  value `"persona-services"`, so the admin host that shares the cache entry keeps hitting it.
- **editor-model-select-lists-available-only**: the persona editor's model select MUST list only
  models whose `available` is not `false` (the data client always sets it, defaulting to true).
- **editor-keeps-switched-off-saved-model**: the editor MUST decide whether the current model is
  switched off from its DRAFT, not from the saved persona: it looks up the draft's `serviceId` in
  the `services` prop and, within that service's `models`, the entry whose id equals the draft's
  `model` with `available === false`. When one is found, the select MUST show that model as the
  current value, labelled with the model's display name (else its id) followed by " (not available)" and placed first after
  the "No model selected" option, together with an inline note that reads "This model is switched
  off in AI Settings. Choose another model, or switch it back on in AI Settings.", so saving other
  fields does not silently change the model. The check is re-evaluated against the draft, so it
  follows a service or model the user changes before saving.
- **editor-model-select-disabled-when-empty**: the model select MUST be disabled when the draft
  has no service, or when its service has no available model and no switched-off current model.
- **editor-service-switch-reset**: when the user picks another service, the editor MUST clear the
  draft's model unless the new service lists it with `available` not false. A model the new service
  has switched off is cleared, never carried over as "(not available)": that label is only for a
  persona already saved on a model its own service later switched off. The reset runs in the
  Service select's change handler, never on a render, so it does not run when the `services` prop
  reloads or when a persona opens on a switched-off model, and it keeps the model when the new
  service is not in `services`.
- **editor-model-browser-available-only**: the editor MUST hand `renderModelDetails` the active
  service with only the models whose `available` is not `false`, the same list the model select
  offers, so the host's browser never offers a switched-off model.

### Special interests and interest documents

- **special-interests-list-must-filter-by-persona**: listing special interests MUST always pass
  `personaId` as a query filter; omitting it would return every special interest in scope,
  across all of the personas there, not just this one.
- **special-interests-name-the-workspace**: listing, creating, updating and removing a special interest MUST
  send the `workspace` of the persona's owner, resolved from the persona's own `ownerKind` and `ownerId` and not
  from the host's `workspaceSlug`, which some hosts do not give. Without it the backend
  answers only the interests the caller declared, so an administrator would not see what the maker did. The
  cache entry of the list MUST name the workspace it was read for.
- **special-interest-update-strips-immutable-fields**: updating a special interest MUST strip
  `personaId` and `bucketId` from the patch body before sending, even when the caller supplies
  them, since the server treats a `personaId` change as a 400 and always assigns `bucketId`
  itself.
- **interest-documents-act-as-persona**: every interest-document operation MUST include
  `?asType=persona&asId=<personaId>`, since the research-corpus bucket's access grant is held by
  the persona, not the calling user.
- **interest-documents-permission**: creating an interest document MUST send `permission`, the letters the
  document allows the others on the corpus's bucket, as a query parameter when the caller chose one, the empty
  set included, and MUST send none otherwise, so that the backend gives the document what new items get there.
- **interest-documents-elsewhere**: the documents of an organization's persona are kept in the organization's
  ecosystem, and the pane MUST list, add and remove them there as anywhere, to whoever the backend lets. When
  that read is a 404 the pane MUST say that they cannot be opened from here, and offer no way to add one.
- **interest-documents-choice**: in the hub, the pane of an interest's documents MUST offer that choice on a
  new document, what new items get there or less and no more, MUST hold Save until it is known what they get
  and say when that could not be read, and MUST show what each document allows, which its owner alone changes.
  A corpus in an ecosystem somebody owns holds no items, and the pane MUST draw nothing of this there.
- **interest-documents-say-searched**: the pane of an interest's documents MUST say that the persona searches
  them only when the persona holds `searchPersonaKnowledge`, read from its tool catalog. Declaring an interest
  gives that tool only when whoever declares it administers the persona. When the persona does not hold it, the
  pane MUST say so: to somebody who may change its tools, that Abilities turns it on, and to anybody else
  (`mayChange: false`), who decides it. When the catalog cannot be read it MUST promise nothing. Declaring or
  removing an interest MUST mark the catalog's cache entry stale.
- **interest-documents-list-whole**: listing interest documents MUST read every page of the /v1 list, by its
  cursor while `has_more`, and answer all of an interest's documents.
- **interest-documents-response-envelope-differs-by-verb**: listing interest documents MUST
  unwrap the /v1 list envelope, while creating/updating MUST treat the response as a bare row —
  the two shapes MUST NOT be assumed interchangeable.

### Idle warmer

- **personas-list-query-definition**: The persona list's read MUST come from one exported query
  definition, `personasListQuery(tenant, workspaceSlug)`, keyed `["personas", tenant, workspaceSlug ??
  null]`, which `PersonasSection` and the idle warmer both read.
- **personas-idle-warmer**: The barrel MUST export `warmPersonas`, a workspace warmer that warms the
  persona list under the principal read at warm time (`readTokenSubject()`, as the section reads it at
  render) and the services list through `@adh-sdk/ai-settings`' `warmAiSettings`. It MUST NOT throw,
  a failed read MUST leave no entry behind for the section to paint as an error, and a failed read MUST
  NOT be reported: no user saw it.
