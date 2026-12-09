
- **List the private session, refuse its words.** Leaving it out would let a
  script count sessions wrongly and make `delete` and `selected` disagree with
  the screen; listing it with `private` true says it is there and nothing more.
- **`contents` is the scrollback**, the standard text-suite name, so scripts
  written for other terminals' dictionaries read it unchanged.
- **One fragment for every app**, so the Kitchen, ADTerminal and ADGit cannot
  drift apart.
