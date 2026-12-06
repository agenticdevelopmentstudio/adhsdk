import type { SettingsTopicId } from "@adh-sdk/adh/settings/topics";

/**
 * The settings sections the admin console offers its user, handed to `UserSettingsSections` as
 * its allowlist by the user workspace's Settings pane.
 *
 * They are the console user's own settings, not the hub account's. An operator signs in to the
 * console as an operator and has no hub account here, so the hub account's sections (Account,
 * Profile, Addresses, Subscription, Usage, Support access and the rest) do not belong on this pane:
 * each reads or writes a hub account. Appearance is the one an operator can own, but only because
 * the pane keeps it local: on a hub site it saves to the signed-in user's account
 * (`useAppearanceSettings` POSTs `/api/v1/account`), and the console mounts the same adh
 * AuthProvider, so SettingsPane wraps the sections in `AppearanceLocalOnly` and the choice stays on
 * this browser. A section added here must likewise write nothing to a hub account.
 *
 * An allowlist, not a list of sections to hide: a section added to the hub later stays off the
 * console until someone adds it here. Which sections the console offers is the console's
 * decision, so the list lives in the console's package.
 */
export const CONSOLE_SETTINGS_SECTIONS = ["appearance"] as const satisfies readonly SettingsTopicId[];
