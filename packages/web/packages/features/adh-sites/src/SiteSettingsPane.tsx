"use client";

export interface SiteSettingsPaneProps {
  slug: string;
}

/** A site's settings. A placeholder: Task 5 draws the form. */
export function SiteSettingsPane({ slug }: SiteSettingsPaneProps) {
  return <h2 className="p-6 text-lg font-semibold text-apt-text">{slug} · Settings</h2>;
}
