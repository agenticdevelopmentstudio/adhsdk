'use client'

import { useId } from 'react'
import Link from 'next/link'
import { ChevronDown, Home, LogOut, Settings, User as UserIcon, Wrench } from 'lucide-react'
import { Avatar, AvatarFallback, AvatarImage } from '@adh-sdk/ui/components/avatar'
import {
  DropdownMenu,
  DropdownMenuTrigger,
  DropdownMenuContent,
  DropdownMenuItem,
  DropdownMenuLinkItem,
  DropdownMenuSeparator,
} from '@adh-sdk/ui/components/dropdown-menu'
import { isModifiedClick } from '@adh-sdk/ui/lib/navigation-guard'
// By PACKAGE PATH: this module ships in the `header` entry, and `slideNavigate` slides only
// when it sees the `push` the `layout` entry's SlideTransitions registered. That needs the
// same module copy, which a relative '../layout/SlideNavigation' would fork (tsup.config.ts).
import { slideNavigate } from '@adh-sdk/adh/layout/SlideNavigation'

export type AvatarMenuUser = {
  /** What this account is CALLED — the personal name when one is known, else the
   *  handle a source falls back to (hub's slug, the email local-part, 'User'; see
   *  `toAvatarUser`). Never empty by contract, which is why the trigger can use it
   *  as its accessible name and the avatar can derive initials from it. */
  name: string
  /** The person's own name, when the backend actually holds one. Present ⇒ the menu
   *  GREETS by its first word; absent ⇒ it prints `name` plainly.
   *
   *  Two fields rather than one because a handle is not a name, and only the source
   *  knows which it handed over: greeting "Welcome mikefullerton!" is worse than
   *  printing the handle. `name` still equals this whenever a name exists, so no
   *  caller has to choose between them for a11y or initials. */
  fullName?: string
  /** The account's handle. Data only — it does NOT gate the Profile row (see
   *  `AvatarMenuProps.profileHref`); a caller that has resolved a slug but knows this
   *  site carries no `/<slug>/profile` route must still withhold `profileHref`. */
  slug?: string
  imageUrl?: string
}

export type AvatarMenuProps = {
  user: AvatarMenuUser
  /** Where "Home" points — both the menu's Home row and the name + avatar half of the
   *  split control. Supplied by the registry-aware wrapper (the hub's `/home`, which lands
   *  on the visitor's workspace); defaults to the site root. */
  homeHref?: string
  /** Where the Profile row points, and whether it renders at all — present ⇒ the row
   *  offers it, absent ⇒ the row is omitted. This component resolves no site ids and
   *  holds no route map (same reason `homeHref` arrives pre-built rather than being
   *  derived from a slug here): the `/<slug>/profile` route this row links to does not
   *  exist on every site the shared header renders on, so the registry-aware wrapper
   *  decides, from the account's slug AND the current site's own route map, whether
   *  there is anywhere to send this row — and hands in the finished href only when
   *  both hold. */
  profileHref?: string
  /** The ACCOUNT MODE: this site's account lives at this page. For a host whose account
   *  destinations are a page of its own (the admin console's `/me`, whose rail holds Security and
   *  Settings), where a menu repeating them would be a second copy.
   *
   *  - The name and avatar are the split's link, going here and labelled
   *    "Your account (<name>)". They are drawn exactly as in the split.
   *  - With `onLogout`, the chevron opens a menu holding ONE row, "Sign out", which calls it. There
   *    is no greeting, Home, Profile, settings or Debug Options row (`profileHref`, `settingsHref`,
   *    `onSettings` and `onDebugOptions` are ignored; the header draws Debug Options as the bar's
   *    wrench instead).
   *  - Without `onLogout`, there is nothing for a menu to hold, so the control is the one link:
   *    no chevron, no popup.
   *
   *  Absent, the control is the split with its full menu, as on every other site. So is an empty
   *  string: an unset address is no address, never a link to the page it is on. */
  accountHref?: string
  onLogout?: () => void
  settingsHref?: string
  onSettings?: () => void
  /** Opens the Debug console. Present ⇒ the menu ends with a divider and a "Debug
   *  Options" row; absent ⇒ no row. The caller owns the gate (dev build, or an adh
   *  admin) and the console — this component only offers the door. */
  onDebugOptions?: () => void
  /** Secondary text on the Debug row ("Sim: prod"). Shown, but kept out of the row's
   *  NAME — it is the row's accessible description instead — so the name is stably
   *  "Debug Options" whether or not production is being simulated. */
  debugOptionsHint?: string
}

/** The first whitespace-delimited word of a name — "Mike" from "Mike Fullerton".
 *  A greeting takes the first word, never the whole form: "Welcome Mike Fullerton!"
 *  reads like a form letter. A single-word name is its own first word. */
function firstNameOf(name: string): string {
  return name.trim().split(/\s+/)[0] || name
}

function initialsOf(name: string | undefined | null): string {
  if (!name) return ''
  return name
    .split(/\s+/)
    .filter(Boolean)
    .slice(0, 2)
    .map((part) => part[0]?.toUpperCase() ?? '')
    .join('')
}

/**
 * The signed-in account control. With `accountHref` it is the account mode (the admin console):
 * the name and avatar link to the account's own page, and the chevron's menu holds Sign out alone
 * (or there is no chevron, without `onLogout`). Otherwise: a split button in the bar — the account's first name (or
 * slug) and avatar as a link Home, beside a chevron that opens the menu — and under it the user's name
 * plus the account destinations — Home, Profile, User Settings, Log out — and, for a
 * developer or an adh admin only, Debug Options, last and behind its own divider.
 *
 * It is an ACCOUNT menu, not a nav menu. A site's own destinations live in the bar
 * and in the site-name menu (the brand dropdown); routing them through here as well
 * grew this popup to the length of the site's whole feature list.
 *
 * **This menu is CLOSED at SIX rows. Add nothing further** — no seventh row, no slot,
 * no prop that lets a host inject one. Not a workspace picker, not a theme toggle,
 * not a docs link, not a site-specific action. Everything proposed for here already
 * has a home: `AdhHeader`'s bar slots (`navLinks`, `trailingNavLinks`, `preAuthLinks`,
 * `leadingActions`) or `SiteMenu`, which is also where the bar's links go below
 * 768px. The rows are what was LEFT after this popup had absorbed the hub's whole
 * feature list and had to be emptied again; there is no threshold at which one more
 * is harmless, which is why the rule is a count and not a taste. Profile, and then
 * Debug Options (moved here from a bug-glyph dropdown of its own in the bar), were added
 * by the repo owner's explicit instruction — which is the only way the count moves.
 * (Repo rule: `.claude/skills/project-guidelines/topics/ui-development.md`.)
 * The account mode (`accountHref`) holds ONE row, Sign out, and is not a way to add a row.
 */
export function AvatarMenu({
  user,
  homeHref = '/',
  accountHref,
  profileHref,
  onLogout,
  settingsHref,
  onSettings,
  onDebugOptions,
  debugOptionsHint,
}: AvatarMenuProps) {
  // The Debug row's name and description, by reference (see that row).
  const debugLabelId = useId()
  const debugHintId = useId()
  const avatarInner = (
    <Avatar className="adh-avatar-menu-trigger__avatar">
      {user.imageUrl && <AvatarImage src={user.imageUrl} alt={user.name} />}
      <AvatarFallback>{initialsOf(user.name) || <UserIcon className="adh-avatar-menu-trigger__fallback-icon" />}</AvatarFallback>
    </Avatar>
  )

  // The icon LEADS the label in every item (the label keeps `flex: 1`, so it still
  // fills the row) — one column of glyphs down the left edge reads as a list of
  // destinations, where a trailing icon read as a per-row affordance.
  const settingsBody = (
    <>
      <Settings className="adh-avatar-menu__item-icon" />
      <span className="adh-avatar-menu__item-label">User Settings</span>
    </>
  )
  // `onSettings` WINS over `settingsHref`, the same precedence the switchers' settings gear
  // applies (`settingsTrailing` in menuChrome.tsx, shared by SiteMenu and WorkspaceMenu).
  // SiteHeader passes both — a resolved `onSettings` (its own prop, else the settings
  // overlay's openSettings once signed in) and whatever `settingsHref` its caller supplied —
  // and only suppresses the href for the switcher. Ordering them the other way round here made
  // one header answer the same click two ways: the switcher opened the in-page overlay while
  // the avatar menu navigated to the hub, on any site whose caller passes a href. In-page
  // beats a cross-site navigation whenever both are available.
  const settingsItem = onSettings ? (
    <DropdownMenuItem onClick={onSettings} className="adh-avatar-menu__item">
      {settingsBody}
    </DropdownMenuItem>
  ) : settingsHref ? (
    <DropdownMenuLinkItem render={<Link href={settingsHref} />} className="adh-avatar-menu__item">
      {settingsBody}
    </DropdownMenuLinkItem>
  ) : null

  // What the bar CALLS this account, beside the avatar: the first word of the person's own
  // name when the backend holds one, else their handle (the repo owner's rule: "first name,
  // else the slug"). `user.name` is the last resort only because a source may have neither —
  // it is never empty, so the label never collapses to nothing.
  const barLabel = user.fullName ? firstNameOf(user.fullName) : (user.slug || user.name)

  // The chevron half of the split, shared by the account mode and the full menu below. The
  // trigger is the chevron alone; the name + avatar beside it are the link half of the split.
  // The person's name is still the trigger's ACCESSIBLE name.
  const chevronTrigger = (
    <DropdownMenuTrigger
      className="adh-avatar-menu-trigger adh-avatar-split__menu"
      aria-label={`Open ${user.name} menu`}
    >
      <span className="adh-avatar-menu-trigger__chevron" aria-hidden="true">
        <ChevronDown className="adh-avatar-menu-trigger__chevron-icon" />
      </span>
    </DropdownMenuTrigger>
  )

  // The account mode with a session to end (see `accountHref`): the split, with its link half going
  // to the account's page and its menu holding Sign out alone. Everything else this menu offers
  // elsewhere lives on that page, so the menu repeats none of it. "Sign out", not "Log out": the
  // admin console, the only caller, uses that word on every surface, including its failure line.
  if (accountHref && onLogout) {
    return (
      <div className="adh-avatar-split">
        <Link
          href={accountHref}
          className="adh-avatar-split__home"
          // Named for where it goes, as the split's Home half is; the visible label is the person.
          aria-label={`Your account (${barLabel})`}
        >
          <span className="adh-avatar-split__name">{barLabel}</span>
          <span className="adh-avatar-menu-trigger__avatar-wrap">{avatarInner}</span>
        </Link>
        <DropdownMenu>
          {chevronTrigger}
          <DropdownMenuContent className="adh-avatar-menu" align="end" sideOffset={8}>
            <DropdownMenuItem onClick={onLogout} className="adh-avatar-menu__item">
              <LogOut className="adh-avatar-menu__item-icon" />
              <span className="adh-avatar-menu__item-label">Sign out</span>
            </DropdownMenuItem>
          </DropdownMenuContent>
        </DropdownMenu>
      </div>
    )
  }

  // The account mode with no session row to offer: the same outline, name and avatar, as one link
  // and nothing else. No DropdownMenu is mounted at all, so there is no trigger to find and no
  // popup to open — a menu with nothing in it would be a door to an empty room.
  if (accountHref) {
    return (
      <div className="adh-avatar-split">
        <Link
          href={accountHref}
          className="adh-avatar-split__home adh-avatar-split__home--whole"
          // Named for where it goes, as the split's Home half is; the visible label is the person.
          aria-label={`Your account (${barLabel})`}
        >
          <span className="adh-avatar-split__name">{barLabel}</span>
          <span className="adh-avatar-menu-trigger__avatar-wrap">{avatarInner}</span>
        </Link>
      </div>
    )
  }

  return (
    // A SPLIT control, two buttons wearing one outline: the name + avatar half is a plain link
    // Home (the most common thing anyone wants from their own avatar), the chevron half opens
    // the account menu. Two real controls rather than one trigger with a click-target
    // trick, so each has its own role, name and focus stop.
    <div className="adh-avatar-split">
      <Link
        href={homeHref}
        className="adh-avatar-split__home"
        // Named for where it goes, not for whom: the visible label is the person, but a
        // screen reader or a voice command wants the destination.
        aria-label={`Home (${barLabel})`}
      >
        <span className="adh-avatar-split__name">{barLabel}</span>
        <span className="adh-avatar-menu-trigger__avatar-wrap">{avatarInner}</span>
      </Link>
      <DropdownMenu>
        {/* The trigger is the chevron alone; the name + avatar beside it are the Home half of
            the split. The name is still the trigger's ACCESSIBLE name (and heads the popup). */}
        {chevronTrigger}
        <DropdownMenuContent className="adh-avatar-menu" align="end" sideOffset={8}>
          {/* A greeting when we know the person's name, the bare handle when we do
              not. Same element and same class either way, so the row keeps its one
              style and nothing has to reason about which shape is showing. */}
          <div className="adh-avatar-menu__header">
            <div className="adh-avatar-menu__identity">
              <span className="adh-avatar-menu__name">
                {user.fullName ? `Welcome ${firstNameOf(user.fullName)}!` : user.name}
              </span>
            </div>
          </div>
          <DropdownMenuSeparator />
          <DropdownMenuLinkItem render={<Link href={homeHref} />} className="adh-avatar-menu__item">
            <Home className="adh-avatar-menu__item-icon" />
            <span className="adh-avatar-menu__item-label">Home</span>
          </DropdownMenuLinkItem>
          {profileHref && (
            <DropdownMenuLinkItem
              // Profile SLIDES in, as if pushed onto a stack, and Back (button or swipe) slides it
              // off again to wherever it was opened from — it is a destination you visit and
              // return from, not a section you switch to. Still the same Link and the same push:
              // a modified click (new tab), a click the unsaved-changes guard has already
              // intercepted, or a browser that cannot animate all fall through to it untouched.
              render={
                <Link
                  href={profileHref}
                  onClick={(e) => {
                    if (e.defaultPrevented || isModifiedClick(e)) return
                    if (slideNavigate(profileHref)) e.preventDefault()
                  }}
                />
              }
              className="adh-avatar-menu__item"
            >
              <UserIcon className="adh-avatar-menu__item-icon" />
              <span className="adh-avatar-menu__item-label">Profile</span>
            </DropdownMenuLinkItem>
          )}
          {settingsItem && (
            <>
              <DropdownMenuSeparator />
              {settingsItem}
            </>
          )}
          {onLogout && (
            <>
              <DropdownMenuSeparator />
              <DropdownMenuItem
                onClick={onLogout}
                className="adh-avatar-menu__item"
              >
                <LogOut className="adh-avatar-menu__item-icon" />
                <span className="adh-avatar-menu__item-label">Log out</span>
              </DropdownMenuItem>
            </>
          )}
          {/* Last, and after Log out: it is a developer's tool, not an account
              destination, so it sits apart from the rows every visitor uses.

              Named by its label span and DESCRIBED by the hint, both by reference. A
              menuitem with neither takes its name from all of its text, which made it
              "Debug OptionsSim: prod" while production was being simulated — a row a
              screen reader, a voice command ("click Debug Options") and a role query
              could no longer find by its name, in exactly the state a developer most
              needs to get back into the console to leave. */}
          {onDebugOptions && (
            <>
              <DropdownMenuSeparator />
              <DropdownMenuItem
                onClick={onDebugOptions}
                className="adh-avatar-menu__item"
                aria-labelledby={debugLabelId}
                aria-describedby={debugOptionsHint ? debugHintId : undefined}
              >
                <Wrench className="adh-avatar-menu__item-icon" />
                <span id={debugLabelId} className="adh-avatar-menu__item-label">
                  Debug Options
                </span>
                {debugOptionsHint && (
                  <span id={debugHintId} className="adh-avatar-menu__item-hint">
                    {debugOptionsHint}
                  </span>
                )}
              </DropdownMenuItem>
            </>
          )}
        </DropdownMenuContent>
      </DropdownMenu>
    </div>
  )
}
