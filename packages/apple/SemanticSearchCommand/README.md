# semantic-search

A command-line tool that answers for a local semantic search database in JSON
lines. It fills a SQLite file with documents, answers keyword, semantic and
combined queries over them, and filters on metadata fields whose names the
caller chooses. It runs on this machine alone: it downloads nothing and has no
default path for a database or a model.

This folder holds the executable and the script that builds it. The command
itself is the framework `AgenticDeveloperHubSDKSemanticSearchCLI`
([`../AgenticDeveloperHubSDK/SemanticSearchCLI/`](../AgenticDeveloperHubSDK/SemanticSearchCLI)).

The rules are in the recipes, and this page does not repeat them:

- [`search-command`](../../../cookbook/ingredients/semantic-search/search-command.md):
  what each operation reads, does and prints;
- [`search-command-build`](../../../cookbook/ingredients/semantic-search/search-command-build.md):
  the build, the gathered directory and its check.

Why it is built this way:
[`docs/architecture/semantic-search-command.md`](../../../docs/architecture/semantic-search-command.md).
From Python, use [`apt_local.search`](../../local/README.md#search).

## Build it

```bash
python3 packages/apple/SemanticSearchCommand/build.py --out DIR --derived-data DIR
```

It builds in Release, gathers the command into `--out`, checks the result and
prints one JSON object. On success the object has `ok` true and the command's
path as `binary`; on failure it has `ok` false and a `reason`, the script exits
1, and an earlier `--out` is left as it was. `--derived-data` is Xcode's build
folder. Give the same one each time, so the next build is a short one. The
build's own output is in `semantic-search-build.log` in that folder.

A machine needs, before it can build:

- macOS 26 or later, and Xcode, installed and selected (`xcodebuild -version` runs);
- Python 3;
- the shared Swift packages in `~/Library/Developer/SharedPackages`
  ([how they get there](../../../docs/architecture/shared-external-packages.md)).

To check a gathered directory, the one a build wrote or a copy of it:

```bash
python3 packages/apple/SemanticSearchCommand/build.py --verify DIR
```

It fails, with what is wrong in the `reason`, when a framework or a resource
bundle is missing or is one that nothing in the directory uses, and when the
command does not run or is another version than the checkout's.

### The gathered directory

| Path | What it is |
|---|---|
| `semantic-search` | The command. |
| `Frameworks/` | The frameworks it loads from the build, and no others. |
| `<name>.bundle` | The resource bundles their code opens, and no others. |

Keep them together. The directory can be copied anywhere with its links kept
(`cp -R`), and the command is run by its path.

### From a consumer's install

A repo that carries adhsdk as a submodule runs `build.py` from the submodule in
its own install, and decides where both folders go:

```bash
python3 external/adhsdk/packages/apple/SemanticSearchCommand/build.py \
  --out "$INSTALL_DIR/semantic-search" --derived-data "$BUILD_DIR"
```

It can be run from any working directory, since the script finds the checkout
from its own place. The install then passes the `binary` path it printed to
whatever runs the command. Nothing in adhsdk fixes an installed location.

## Use it

```
semantic-search index  --db PATH --model PATH   < documents.jsonl
semantic-search search --db PATH [--model PATH] < queries.jsonl
semantic-search status --db PATH [--model PATH] [--ids]
semantic-search --version
```

`--db` is the database file. `--model` is the directory of an embedding model
bundle. `--version` prints `semantic-search <version>`, from [`VERSION`](VERSION).

**`index`** makes the database hold the documents on stdin and no others. Each
line is one document:

```json
{"id": "d1", "title": "Trip", "content": "We drove to the coast.", "entries": [{"team": "a", "day": "2026-03-05"}]}
```

It reports its progress on stderr as it embeds, and prints one summary line.
The rules are under **Index** in the
[recipe](../../../cookbook/ingredients/semantic-search/search-command.md#behavioral-requirements).

**`search`** answers each query on stdin with one line:

```json
{"id": "q1", "text": "a drive by the sea", "where": {"team": ["a", "b"]}, "range": {"day": {"from": "2026-03"}}}
```

```json
{"hits": [{"chunk": 0, "content": "We drove to the coast.", "document_id": "d1", "entries": [{"day": "2026-03-05", "team": "a"}], "similarity": 0.81}], "id": "q1"}
```

The query's other keys are `terms`, `mode` and `limit`. What each key means,
which queries need `--model` and how the conditions are read are under
**Search** in the
[recipe](../../../cookbook/ingredients/semantic-search/search-command.md#behavioral-requirements).

**`status`** prints one line of counts, with the model's state when `--model`
is given. With `--ids` one line for each held document follows.

The exit status is 0 for an answer, 2 for bad input, 3 for the model, 4 for the
database and 5 for an answer that could not be written to stdout. A run that
fails writes one error event to stderr. It prints nothing on stdout, except that
with 5 a part of the answer may have been written.

## Tests

- The command: the scheme `AgenticDeveloperHubSDKSemanticSearchCLI` in the SDK's project.
- The script: `python3 packages/apple/SemanticSearchCommand/build_test.py`.
- The built command with a real model: `packages/local/tests/test_search_live.py`
  ([how to run it](../../local/README.md#tests)).
