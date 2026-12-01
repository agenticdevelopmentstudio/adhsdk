import type { Metadata } from "next";
import type { ReactElement } from "react";
import { Privacy } from "@adh-sdk/adh/legal";
import { canonicalOnly } from "@adh-sdk/adh-registry/seo";

export const metadata: Metadata = {
  // Self-referential canonical for `/privacy` — see the note on
  // `SiteSeo.path` for why this belongs on the page, not the layout.
  ...canonicalOnly("/privacy"),
  title: "Privacy Policy",
  description:
    "How we collect, use, and share information across the Agentic Developer family of sites.",
};

export default function Page(): ReactElement {
  return <Privacy />;
}
