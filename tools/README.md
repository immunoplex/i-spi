# tools

Developer tools that are not part of the app. This folder is outside `src/`, so it is not copied
into the Docker image (the Dockerfile copies `./src/` only). The repository had no `tools/` or
`scripts/` folder before; this one was created for the generator below.

## cards_docs.R

Generates the pattern documentation from the 19 pattern cards (`src/help/patterns/*.yaml`):

| Output | Content |
|---|---|
| `src/help/pattern_notes/P1.md` to `L10.md` | One help topic per card (help id `patterns.<id>`, title equal to the card's title) |
| `src/help/pattern_notes/index.md` | The index topic `patterns.index`: upper end, then lower end, with the In brief line and the evidence labels of each card |
| `docs/patterns.md` | The same content as one reference document, with the pattern tables |

The text is copied from the cards. The only hand-written text is in the generator: the introduction,
the wording of the four evidence labels (as in the Fit diagnostics report), the section headings and
the note on how the pages are made. Every generated file starts with the header
"Generated from src/help/patterns by tools/cards_docs.R; do not edit".

### How to run it

From the repository root (it needs R with the `yaml` and `jsonlite` packages):

```
Rscript tools/cards_docs.R
```

### When to run it

After any edit of a card in `src/help/patterns`: edit the card, run the generator, and commit the
card together with the regenerated files. The test `src/test-cards-docs.R` fails when the committed
files differ from a fresh run, so a card edit without a rerun is caught.

To change the wording of a generated page, edit its card, not the generated file. To change the
generator's own wording or layout, edit `tools/cards_docs.R` and rerun it.
