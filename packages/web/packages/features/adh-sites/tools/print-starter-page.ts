// Prints the starter page (`starterSitePage()`: one freshly added element of every catalog kind)
// as JSON on stdout, two-space indented with a trailing newline. Run by build_starter_page.py with
// the package's tsx and `--conditions=development`, so `@adh-sdk/site-renderer` is read from its
// source and never from a stale dist.
import { starterSitePage } from '../src/site-document-edit';

process.stdout.write(`${JSON.stringify(starterSitePage(), null, 2)}\n`);
