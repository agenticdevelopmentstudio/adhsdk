"use client";

export interface SiteViewPaneProps {
  slug: string;
}

/** One site in the detail panel. A placeholder: Task 4 draws its header, banner and live page. */
export function SiteViewPane({ slug }: SiteViewPaneProps) {
  return <h2 className="p-6 text-lg font-semibold text-apt-text">{slug}</h2>;
}
