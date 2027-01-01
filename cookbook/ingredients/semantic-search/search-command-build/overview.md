
`packages/apple/SemanticSearchCommand/` holds the Xcode project with the one `semantic-search` tool target, its `VERSION` file, `build.py`, and a `README.md` for those who build and run the command. The tool is a few lines that connect the process to the library; everything the command does is the recipe `cookbook/ingredients/semantic-search/search-command`.

```
python3 packages/apple/SemanticSearchCommand/build.py --out DIR --derived-data DIR
python3 packages/apple/SemanticSearchCommand/build.py --verify DIR
```

The first form builds the command and gathers it into `--out`. The second checks a gathered directory, the one a build wrote or a copy of it. Where the directory goes, and when to build, is the caller's.

