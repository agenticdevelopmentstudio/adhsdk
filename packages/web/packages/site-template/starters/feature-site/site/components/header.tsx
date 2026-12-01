import type { ReactElement } from "react";
import { MarketingFrameHeader } from "@adh-sdk/adh/marketing";

import site from "@/site.config";

import "./header.css";

/** The site template's `header` slot: on `/`, the header every other route wears, in place of
 *  the frame's bar, so a signed-in reader lands on a page that knows them. */
export function Header(): ReactElement {
  return <MarketingFrameHeader {...site.shell} />;
}
