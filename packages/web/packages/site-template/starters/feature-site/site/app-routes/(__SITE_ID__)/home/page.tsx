import type { ReactElement } from "react";

import { home } from "@/words";

/**
 * /home: coming soon, behind hub sign-in (home/layout.tsx gates it).
 *
 * The site has no workspace yet, so there is no SiteHomeRoute to mount. The shared
 * `SiteHomePlaceholder` was the other candidate, but its heading is fixed to "Your <site>
 * workspace", which promises a workspace that does not exist. So the page is drawn here, in the
 * shared placeholder's classes (`adh-home-placeholder*`, from `@adh-sdk/adh/family.css`), so it
 * wears the same type and spacing. The words are adhcontent's
 * (`content/__SITE_ID__website/site/home.md`).
 *
 * Replace it with a SiteHomeRoute once the site has a home model.
 */
export default function HomePage(): ReactElement {
  return (
    <section className="adh-home-placeholder">
      <p className="adh-home-placeholder__eyebrow">{home.eyebrow}</p>
      <h1 className="adh-home-placeholder__title">{home.title}</h1>
      <p className="adh-home-placeholder__text">{home.blurb}</p>
    </section>
  );
}
