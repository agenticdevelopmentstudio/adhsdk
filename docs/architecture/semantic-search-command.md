# The semantic-search command and its Python client

Status: finished and merged, at semantic-search 0.1.3 and apt-local 0.1.8; no
consumer uses it yet. Built by the development contract `generic-search` (opened
2027-01-01), the second of the six contracts that remove what narratives
duplicates. No narratives file changed.

This doc is the *why* and the shape. The rules live in three recipes, all at
status `draft`, and this doc does not restate them:

- [`cookbook/ingredients/semantic-search/search-command`](../../cookbook/ingredients/semantic-search/search-command.md):
  the command line, the protocol, the operations and the entries table;
- [`cookbook/ingredients/semantic-search/search-command-build`](../../cookbook/ingredients/semantic-search/search-command-build.md):
  the executable, `build.py` and the gathered directory;
- [`cookbook/ingredients/apt-local/search-client`](../../cookbook/ingredients/apt-local/search-client.md):
  the Python calls, their errors and the progress relay.

How to build and run it:
[`packages/apple/SemanticSearchCommand/README.md`](../../packages/apple/SemanticSearchCommand/README.md).
How to call it from Python: [`packages/local/README.md`](../../packages/local/README.md#search).

## What it is and where it sits

`semantic-search` lets a tool in any language use the SDK's semantic and keyword
search engine as a subprocess. It has three operations: `index`, `search` and
`status`.

| Layer | Where | Holds |
|---|---|---|
| Python client | `packages/local/src/apt_local/search.py` | runs the command, one function per operation |
| Executable | `packages/apple/SemanticSearchCommand/` | connects a process to the library; `build.py` builds and gathers it |
| Command | `packages/apple/AgenticDeveloperHubSDK/SemanticSearchCLI/` | arguments, protocol, exit codes, operations, the entries table |
| Engine | `packages/apple/AgenticDeveloperHubSDK/SemanticSearchStore/`, `SemanticSearch/` | passages, vectors, the keyword index, fusion ([spec](../specs/ingredients/semantic-search.md)) |

Dependencies point down the table. The engine knows nothing of documents'
metadata; the command gives it a subquery that picks documents.

Registration in the repo: versionr product `semantic-search` (its `VERSION` is
in the executable's folder), two abstractr tiers, three cookbook code locations,
and the step `semantic-search-build` of `deployment/run-local-ci`, which runs
the build script's tests.

## Decisions and why

**The library and the executable are split.** The library is the whole command
behind one function that is handed stdin's lines, two output functions and a
function that loads the model. So the tests run the whole command in their own
process with a fake embedder, and a native tool can call it without starting a
process. The executable has a project of its own because other repos reference
the SDK's project, which holds only frameworks and test bundles.

**The caller names the metadata fields.** A document carries a list of entries,
each an object of strings. The command has no list of known fields, so a
consumer adds one without a change here. Several entries per document, and not
one, because one text can stand for several of a consumer's records. That is
also why a query's conditions must be met by one entry: two records that each
meet half of a question do not answer it.

**Entries are JSON in one table of the command's own.** A field needs no column
and no declaration. The recipe's Design Decisions give the measurements against
one row per field. The engine's tables stay as the engine made them, so a
database that another tool filled with the same engine keeps its vectors.

**One condition picks the documents and the entries.** `EntryConditions` makes
the SQL once. The engine's search uses it to pick documents and the command uses
it to pick the entries a hit carries, so the two follow the same rules, and the
limit applies to documents that passed. They are two reads, and an `index` that
commits between them can make them differ (the recipe's Edge Cases).

**Text is compared by its bytes.** SQLite compares so, and Swift's `String` does
not: it takes two Unicode forms of one text for equal. Mixing the two lost
documents and metadata in silence, so the command compares by bytes wherever it
compares an id, a title, a field name or a value. The exception is a key given
twice in one object, which is refused in either form.

**Engine changes**, each of something that could not be put right from outside:

- The engine's semantic search took two neighbouring documents whose ids differ
  only in Unicode form for one, and returned one of them. `VectorIndex` now
  compares ids by their bytes.
- Opening a store ran the schema in a write transaction, so `search` and
  `status` failed while `index` was writing. The store now writes at open only
  when something is missing.
- A text was split inside the transaction that stores it. `SemanticSearchStore`
  now also splits a text on its own (`passages(title:content:)`), and `index`
  does that between its transactions. The recipe's `index-transactions` gives
  the bounds of one. `indexDeviceDocument` splits before its write too.
- `PassageChunker` counted what was left of a block at every cut, so its time
  grew with the square of the block's length. It now looks no further than the
  cut, and cuts at the same places, so vectors already made stay good.

**The opener waits for a locked file.** SQLite does not wait, whatever the busy
timeout, to switch a file to WAL while another connection holds its RESERVED
lock, so of two runs that opened one new database file together one could fail
at once. `BoundedDatabase`, through which the command opens its file, now tries
again; its recipe's `open-retries-busy` (`cookbook/data/storage/database`) gives
the rule and how long an open can take. The opener can also need the write lock
for a file that is in WAL mode already, so another process's lock can make
`search` and `status` wait and then exit 4: the command recipe's `status-opens`
says when.

**Readers wait as long as the writer.** GRDB gave a pool's readers a busy timeout
of ten seconds whatever `BoundedDatabase` was told. They now get the one it was
given, five seconds unless its caller says otherwise.

**These changes reach the whole SDK.** The two in `Database/BoundedDatabase.swift`
hold for every store that opens its file through it, the daemon's, the event
store's and the browser's among them, and the one in
`SemanticSearch/PassageChunker.swift` for every app that indexes through
`SemanticSearchStore`.

**The client is given every path.** Where the command, the database and the
model are is the consumer's, so neither the client nor the command looks for
them, and no installed location is fixed here.

**Only what the command loads is gathered.** Copying every framework of the
build, as narratives does, makes a directory of about 1 GB.

## What came from narratives' command

Kept from `apple/NarrativesSearch` and `scripts/narratives/search.py`: the three
operations, one JSON object per line, the exit codes, the summary, the progress
and error events, the three modes with their fusion, and the way the client
serves the three streams at once.

Changed:

- a record with fixed fields became an entry with the caller's fields, and the
  fixed filters became `where` and `range`;
- a hit's entries come in the order they were indexed, not sorted;
- a stdin that cannot be read is bad input, and an answer that cannot be written
  has an exit code of its own, 5;
- what would be dropped or replaced without a word is refused: a key given twice
  in one object, a key the protocol does not name, input that is not UTF-8, and
  in a query a null;
- the client reads no configuration: every path is an argument;
- the client does not refuse documents that would empty a database. That is a
  rule of narratives' own, and stays with it.

## Open

- No consumer uses the command or the client yet. Narratives adopts them in the
  fifth contract, which also decides which install builds the command and where
  it goes, and moves narratives' records into entries.
- If narratives changes its command after commit `5abf89e`, that contract brings
  the difference over.
- The three recipes are still `draft`.
- `search` and `status` open the database for writing, so a file that cannot be
  written exits 4. A read-only open is no way out: SQLite fails it on a database
  in WAL mode whose `-wal` and `-shm` files are missing, as they are beside a
  copy of the file alone.
- `NotationsStore` and `ProjectDatabase` do not open through `BoundedDatabase`.
  Their switch to WAL can still fail at once when another connection holds the
  RESERVED lock, though their comments say that the busy timeout covers it.

## Provenance

Derived from the contract's decisions and notes (`devcontract decision list
--project adhsdk --slug generic-search`, D1 to D20), and from the merged ranges
`b6c99176431d..2b8ef83bd60d` (phase 1: `status`, the build and the client),
`768714ac96b5..41f52d17f606` (phase 2: `index`), `41f52d17f606..2a408990ec73`
(phase 3: `search`) and `7f133e3e5df4..b2589cb2a2ff` (phase 4: the code review's
fixes) on adhsdk main. Phase 5 ran the tests and changed no code. The judge of
the whole contract found every criterion met on its first attempt (2027-01-02),
with all the tests passing, the live ones with a real model among them.
