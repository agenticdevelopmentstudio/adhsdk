
The shared `CodeSnippet` in `@adh-sdk/ui`: a bordered block that shows a piece of code verbatim in a monospace face. Per the source comment it "follows the Code card in the ADH Sites elements mockup" (`pre.code`): the block scrolls sideways instead of wrapping (or wraps, with `wrap`), the language appears as a small label, and a copy button sits in the top-right corner.

It takes three props: `code` (the text, required), `language` (an optional label) and `className`. The source states that there is no syntax highlighting: "`ui` cannot import a highlighter, so the code renders as plain text."

The copy button is the shared [adc.recipe.ui.copy-button](cookbook:ecaba9e2-de10-45ac-80d8-398e9ab02626) with the label `Copy code`; the clipboard behavior, the success flash and the silent failure on a denied clipboard all belong to it. `CodeSnippet` is stateless and is marked `"use client"` because the copy button is a client component.

