import type { Metadata } from "next";
import type { ReactElement } from "react";
import { Terms } from "@adh-sdk/adh/legal";
import { canonicalOnly } from "@adh-sdk/adh-registry/seo";

export const metadata: Metadata = {
  // Self-referential canonical for `/terms` — see the note on
  // `SiteSeo.path` for why this belongs on the page, not the layout.
  ...canonicalOnly("/terms"),
  title: "Terms of Service",
  description:
    "The terms that govern your use of the Agentic Developer family of sites.",
};

export default function Page(): ReactElement {
  return <Terms />;
}
