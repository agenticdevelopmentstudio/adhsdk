/**
 * The site's own words for the pages it adds to the template: today only /home's.
 *
 * The JSON is written by content-buildr's copy kind (adhcontent's
 * `content/__SITE_ID__website/content-buildr.json`) from `site/home.md` there, and is never
 * edited by hand. To change what the page says, edit the markdown and run
 * `python3 tools/content.py update __SITE_ID__website` from adhcontent. The import is typed by
 * the JSON itself, so a heading renamed in the markdown is a typecheck failure here.
 *
 * The site-wide words (`site.json`) are read by the template's layout, not here.
 */
import homeJson from "./content/site/home.json";

export const home = homeJson;
