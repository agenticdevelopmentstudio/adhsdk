import type { SettingsTopicId } from "@adh-sdk/adh/settings/topics";

/**
 * The settings sections the admin console offers its user, handed to `UserSettingsSections` as
 * its allowlist by the user workspace's Settings pane.
 *
 * They are the console user's own settings, not the hub account's. An operator signs in to the
 * console as an operator and has no hub account here, so the hub account's sections (Account,
 * Profile, Addresses, Subscription, Usage, Support access and the rest) do not belong on this pane:
 * each reads or writes a hub account. Appearance is the one that does not: it needs no backend
 * (it is local theme, see `API_PATHS` in `@adh-sdk/adh`'s settings/registry.tsx), so it is the
 * section an operator account can own.
 *
 * An allowlist, not a list of sections to hide: a section added to the hub later stays off the
 * console until someone adds it here. Which sections the console offers is the console's
 * decision, so the list lives in the console's package.
 */
export const CONSOLE_SETTINGS_SECTIONS = ["appearance"] as const satisfies readonly SettingsTopicId[];
