---
id: f9b908a4-e0b6-4465-b663-fc7a9190f3ca
title: "Browser Page Close"
type: ingredient
version: 1.5.2
status: review
language: en
created: 2026-12-31
modified: 2027-01-01
author: Mike Fullerton
copyright: 2026 Mike Fullerton
license: MIT
summary: "When a page's window.close() may close its browser pane tab: a script opened the tab, or the tab has only ever held the one page, a fact that is stored with the tab and outlives a relaunch."
platforms:
  - swift
  - macos
tags:
  - browser
  - tabs
  - window-close
  - security
  - persistence
depends-on: []
related: []
references:
  - packages/apple/AgenticDeveloperHubSDK/macOS/Features/BrowserPane/WebBrowserPaneViewController.swift (adhsdk)
approved-by: ""
approved-date: ""
---

# Browser Page Close

## Overview

A page can call `window.close()` on itself. This is the browser pane's answer:
which tabs a page may close, what happens to one it may not, and how a tab's
history is remembered so a navigated tab is still refused after an engine swap
or a relaunch. It follows the HTML rule for a script-closable window. A sign-in
popup or an extension's page closes its own tab; a tab the person browsed
through is theirs to close.

It has no view of its own. Closing a tab from its close button or File ▸ Close
Tab is the person's act and is never refused by this rule.

## Behavioral Requirements

- **page-opened-tab-closes**: A page MUST be able to close a tab that a page
  opened as its popup, whatever the tab's history.
- **script-opened-tab-closes**: A page MUST be able to close a tab that a web
  extension opened (`tabs.create`, `windows.create`), whatever the tab's
  history.
- **one-page-tab-closes**: A page MUST be able to close a tab that holds, and
  has always held, the one page, whoever opened it.
- **navigated-tab-refused**: A page MUST NOT be able to close any other tab: one
  that has been through more than one page and that no page or script opened.
- **history-counts-both-ways**: A tab MUST count as navigated while its engine
  can go back or can go forward.
- **history-survives-engine-swap**: A tab that counted as navigated MUST still
  count so after it gets a new engine, whose own history starts empty.
- **extension-page-swap-counts**: A tab showing a page other than the blank one
  MUST count as navigated once it swaps engines to go to or from a web
  extension's page.
- **replaced-page-counts**: A tab that holds a page and is told to load another
  one MUST count as navigated once that other page commits, even when its
  engine never showed the page it held.
- **held-page**: The page a tab holds MUST be the last one it committed or
  changed its own address to, else the one it was restored with, and MUST carry
  over to a new engine. A blank page is none, and the tab kept blank holds none.
- **own-page-is-not-another**: Loading the page a tab holds, a retry of it
  after a failure, a redirect of that load, and that page loading again after
  another address failed MUST NOT make the tab count as navigated.
- **ended-load-is-forgotten**: A load that ends without committing, because it
  failed, was refused or was stopped, while the engine still shows a page MUST
  NOT affect what counts afterwards. The tab holds the page shown, at the address
  that page has by then given itself, and MUST be stored so when the load ends.
- **uncommitted-address-is-not-held**: An address that never commits, because it
  failed, was replaced or became a download, MUST NOT count as a page the tab
  held.
- **download-keeps-held-page**: When a load becomes a download in a tab whose
  engine has shown no page, the tab MUST go back to the page it holds: it is
  stored on it, and a relaunch or a rebuild loads it. When the held page's own
  address is the download, the tab MUST be stored with no address and as
  navigated, and the pane's stored address MUST go too when the tab is in front,
  so that a relaunch does not fetch the file again.
- **download-keeps-shown-page**: When a load becomes a download in a tab whose
  engine has shown a page, the tab MUST stay on that page and MUST NOT count as
  navigated because of it, even when the page's own address is the download.
- **download-taken-once**: A download MUST be taken as the end of the tab's load
  once, when the engine first tells of it, so a load the tab is given after that
  is not mistaken for it. A tab that went back to the page it holds and is given
  no load after that MUST still count as navigated if another page commits.
- **every-load-counts**: The address bar, the host, a script, a web extension
  and the agent MUST all load through the one place this rule is applied.
- **leaving-stored**: A tab whose stored address differs from the page it holds
  MUST be stored as navigated, whatever it was told to load. Once its load is
  done, the page it came to is the one it holds, so a redirected page or one that
  replaced its own address MUST then be stored as not navigated.
- **history-stored**: Each tab in the stored tab list MUST carry whether it
  counts as navigated.
- **history-survives-relaunch**: A tab stored as navigated MUST count as
  navigated when it is restored.
- **one-page-tab-closes-after-relaunch**: A tab stored as not navigated MUST be
  restored as not navigated, so its one page can still close it.
- **history-stored-at-once**: The stored list MUST be written when a tab, in
  front or behind, first counts as navigated, without waiting for another save.
- **unknown-history-refused**: A restored tab whose stored entry does not say
  whether it was navigated MUST count as navigated.
- **unknown-pane-history-refused**: The tab of a pane that stored an address but
  no tab list MUST count as navigated.
- **old-list-readable**: A tab list stored without the navigated value MUST
  still restore every tab in it.
- **opener-forgotten-on-rebuild**: A tab whose engine is rebuilt by a settings
  or storage change MUST stop counting as opened by a page or a script.
- **opener-not-stored**: A restored tab MUST NOT count as opened by a page or a
  script.
- **last-tab-blank**: When the pane's only tab closes, by its page or by the
  person, the pane MUST keep it as a blank tab.
- **last-tab-starts-over**: The tab kept blank MUST drop its opened-by-a-page or
  opened-by-a-script state and its remembered history. It counts as navigated
  again only by what its engine's own history reports.
- **closed-page-replaces-engine**: When a page closes the pane's only tab, the
  blank tab MUST have a new engine.
- **opener-comes-forward**: When a popup in front closes, the tab whose page
  opened it MUST come forward if it is still open.
- **refused-page-stays**: A refused page whose engine is still usable MUST stay
  as it was, on the same engine.
- **refused-page-revived**: A refused page whose engine is already destroyed
  MUST be replaced by a new engine loading the address the tab showed.
- **outcome-logged**: Each request MUST be recorded in the pane's event log as
  `close` or `close-refused`, with the page's host.

## Appearance

Not applicable: this is a rule and its stored state; it draws nothing.

## States

| State | Meaning |
|-------|---------|
| Opened by a page or a script | The page can close the tab. |
| Holds, and has always held, one page | The page can close the tab. |
| Navigated | The page's request is refused. |
| Unknown (stored before the value was kept) | Taken as navigated. |

## Accessibility

Not applicable: it adds no control. The tab strip announces the tabs it shows.

## Conformance Test Vectors

| ID | Requirements | Input | Expected |
|----|-------------|-------|----------|
| page-close-001 | page-opened-tab-closes, opener-comes-forward | A popup opened by the front tab's page asks to close (`testAPopupsPageClosesItsTabAndTheOpenerComesBack`, `testAPopupClosesItselfAndItsOpenerComesForward`) | The popup's engine is torn down; one tab is left; the opener is in front |
| page-close-002 | script-opened-tab-closes | A tab opened with `closableByPage`, with back history, asks to close (`testATabAScriptOpenedClosesWhateverItsHistory`) | The tab closes |
| page-close-003 | one-page-tab-closes | A tab the person opened, one page in its history, asks to close (`testAPageAloneInItsTabsHistoryClosesTheTab`) | The tab closes |
| page-close-004 | navigated-tab-refused, history-counts-both-ways, refused-page-stays | A tab the person opened, with back history, asks to close (`testAPageCannotCloseATabTheUserOpenedAndNavigated`, `testAPageCannotCloseATabBehindTheFrontOneThatTheUserNavigated`) | Nothing closes; the same engine stays |
| page-close-005 | history-counts-both-ways | The same with only forward history (`testForwardHistoryAloneAlsoKeepsTheTab`) | Nothing closes |
| page-close-006 | refused-page-revived, history-survives-engine-swap | A navigated tab's page asks to close and its engine is destroyed; the new engine's page asks again (`testAnIgnoredCloseThatDestroyedThePageGetsANewEngineOnTheSamePage`) | A new engine loads the same address; the second request is refused |
| page-close-007 | extension-page-swap-counts | A tab showing `https://a.example/` goes to an extension's page, which asks to close | Refused |
| page-close-008 | history-stored, history-stored-at-once, history-survives-relaunch | Two tabs, front and behind, each gain back history with no other save; the pane is made again from the same store and both pages ask to close (`testANavigatedTabIsStillRefusedAfterARelaunch`) | Both are stored as navigated at once; both requests are refused |
| page-close-009 | one-page-tab-closes-after-relaunch | A tab stored as not navigated is restored and its page asks to close (`testASinglePageTabMayStillCloseAfterARelaunch`) | The tab closes |
| page-close-010 | unknown-history-refused, old-list-readable | A list with no navigated value is restored and a page asks to close (`testAnOldTabListDecodesAndItsTabsAreRefused`) | Both tabs come back; the request is refused; both are stored as navigated |
| page-close-011 | unknown-pane-history-refused | A store with an address and no tab list (`testAPaneStoredBeforeTabsIsRefusedToo`) | The request is refused |
| page-close-012 | last-tab-blank, last-tab-starts-over | The person closes a navigated only tab on an engine that reports no history; the pane is made again and one page asks to close (`testATabThatBecomesThePanesOwnStartsOver`) | Stored as not navigated; that page can close it |
| page-close-013 | last-tab-blank, closed-page-replaces-engine | The only tab, one page in its history, asks to close (`testAPageAloneInTheOnlyTabsHistoryLeavesABlankTab`) | The engine is torn down; a new one loads the blank page |
| page-close-014 | opener-forgotten-on-rebuild | A popup tab with back history is rebuilt (`rebuildEngine`, as a storage jar change does) and its page asks to close (`testARebuiltPopupTabIsThePanesOwn`) | Refused |
| page-close-015 | opener-not-stored | A popup tab with back history is stored, restored, and its page asks to close (`testARestoredPopupTabIsThePanesOwn`) | Refused |
| page-close-016 | outcome-logged | One request is refused and one allowed (`testEachCloseRequestIsLoggedWithItsHost`) | The event log's navigation channel holds `close` and `close-refused`, each with the host |
| page-close-017 | replaced-page-counts, held-page | A tab restored on page A, which fails offline, is sent to page B; B commits and asks to close (`testANewAddressInARestoredTabWhosePageNeverLoadedIsRefused`) | Stored as navigated; refused |
| page-close-018 | leaving-stored | A restored tab is sent to page C before its page A loads; switching tabs stores the list, and the pane is made again before C commits (`testANewAddressThatNeverLoadedIsStillRefusedAfterAnotherRelaunch`) | The tab is stored on C; C's request is refused |
| page-close-019 | replaced-page-counts, every-load-counts | A script, and in a second run an extension, loads page C into a restored tab still waiting to come forward (`testAScriptLoadingAnotherPageIntoAWaitingTabIsRefused`, `testAnExtensionLoadingAnotherPageIntoAWaitingTabIsRefused`) | C's request is refused; in the extension's run the waiting page does not load over C |
| page-close-020 | replaced-page-counts, held-page | A tab showing A is rebuilt and sent to B before A loads again (`testANewAddressBeforeARebuiltTabsPageLoadsIsRefused`) | B's request is refused |
| page-close-021 | every-load-counts | The agent sends a restored tab to B before its page loads (`testAnAgentsNewAddressInARestoredTabIsRefused`) | B's request is refused |
| page-close-022 | own-page-is-not-another | A restored tab's own address is loaded again after a failure, spelled another way; in a second run it redirects and the tab is rebuilt (`testRetryingARestoredTabsOwnAddressIsNotANewPage`, `testARedirectOfARestoredTabsPageIsNotANewPage`) | The page closes the tab |
| page-close-023 | uncommitted-address-is-not-held | A new tab's first address fails and a second one commits; in a second run a tab holding A is sent to one address that fails and one that becomes a download (`testAFirstAddressThatNeverLoadedIsNotAPageTheTabHeld`, `testAnAddressThatNeverReplacedTheTabsPageIsNotANewPage`) | The page closes the tab |
| page-close-024 | own-page-is-not-another | A page replaces its own address and the tab is rebuilt on it (`testAnAddressThePageReplacedIsNotANewPage`) | The page closes the tab |
| page-close-025 | own-page-is-not-another, uncommitted-address-is-not-held | A tab holding A is sent to an address that fails, then A loads again (`testTheTabsPageLoadingAgainAfterAnotherAddressFailedIsNotANewPage`) | The page closes the tab |
| page-close-026 | ended-load-is-forgotten | A tab showing A is sent to B, which is stopped, and in a second run fails; A then replaces its own address and the tab is rebuilt, or A goes on by `location.replace` (`testAPageReplacingItsAddressAfterAnotherLoadEndedIsNotANewPage`, `testAPageReplacedByItselfAfterAnotherLoadEndedIsNotANewPage`) | Stored as not navigated; the page closes the tab |
| page-close-027 | ended-load-is-forgotten, leaving-stored | A tab showing A is sent to B, stored while B loads, and B is stopped (`testAStoppedLoadIsStoredAsThePageTheTabHolds`) | Stored as navigated while B loads; once it stops, stored on A as not navigated |
| page-close-028 | held-page, ended-load-is-forgotten | A page commits, replaces its own address while still loading and is stopped; the tab is rebuilt (`testAPageReplacingItsAddressBeforeItsLoadIsStoppedIsNotANewPage`) | Stored as not navigated; the page closes the tab |
| page-close-030 | replaced-page-counts, held-page | A tab showing A is rebuilt while on its way to C: told to load B, which redirects there, or following a link of A's, in one run while A is being loaded again; in a further run, after C's load replaced B's (`testARebuildOnTheWayToAnotherPageIsRefused`, `testARebuildOnTheWayToALinkWhileThePageLoadsAgainIsRefused`, `testAReplacedLoadsEndDoesNotHideTheNewOne`) | C's request is refused |
| page-close-031 | leaving-stored | A tab showing A is told to load A again; the person follows a link to C, and the list is stored before C commits; the pane is made again (`testALinkStoredWhileThePageLoadsAgainIsRefusedAfterARelaunch`) | Stored on C as navigated; C's request is refused |
| page-close-032 | leaving-stored, own-page-is-not-another, one-page-tab-closes-after-relaunch | A tab's page is redirected, and in a second run replaces its own address; the list is stored on the way and again when the load ends; the pane is made again (`testAFinishedPageIsStoredAsTheOnePageWhereverItsLoadLed`) | Stored as not navigated; the page closes the tab |
| page-close-033 | download-keeps-held-page, replaced-page-counts | A tab restored on A and not yet loaded, behind and in a second run in front, is sent to a file; the pane is made again and the tab sent to C (`testADownloadInAWaitingTabLeavesItOnThePageItHeld`, `testADownloadInTheFrontTabLeavesThePaneOnThePageItHeld`, and with WebKit itself `testADownloadInARealWebKitTabLeavesItOnThePageItHeld`) | Stored on A as not navigated, the front tab's pane address too, and a rebuild loads A; C's request is refused |
| page-close-034 | download-keeps-held-page | A restored tab's own address becomes a download, behind and in a second run in front (`testAHeldAddressThatBecomesADownloadLeavesANavigatedBlankTab`, `testAFrontTabsHeldAddressThatBecomesADownloadIsNotLoadedByARelaunch`) | Stored with no address, as navigated; in front the pane's address goes too and a relaunch does not load it |
| page-close-035 | last-tab-starts-over, uncommitted-address-is-not-held | A file is downloaded in the tab kept blank (`testADownloadInTheTabKeptBlankLeavesItBlank`) | Stored with no address, as not navigated |
| page-close-036 | download-keeps-shown-page | A tab shows A, its one page; A is loaded again and becomes a download (`testAShownPageThatBecomesADownloadIsStillTheTabsOnePage`) | Stored on A as not navigated; the page closes the tab |
| page-close-037 | download-taken-once, download-keeps-held-page | A restored tab is sent to two files, one after the other, and in a second run to the second before the first is known to be a download (`testASecondDownloadAlsoLeavesTheTabOnThePageItHeld`) | Stored on the page it holds, as not navigated |
| page-close-038 | download-taken-once, replaced-page-counts | A restored tab is sent to a file, and to C before the pane is asked where to save the file (`testAPageAskedForWhileADownloadStartsIsRefused`) | C's request is refused |
## Edge Cases

- **Request from an engine in no tab**: It MUST be ignored; nothing closes and
  nothing is logged.
- **Null and empty input**: A tab stored with no address is restored blank,
  except the front one, which loads the pane's stored address or else the Home
  Page; its navigated value is read the same way. A refused tab with no address
  to go back to MUST be revived on the blank page.
- **Boundary value**: One page is the most a tab can have held and still be
  closed by it; the second page makes it navigated.
- **Unreadable list**: A stored list that cannot be decoded is taken as no list.
  The pane MUST then restore one tab, navigated if an address was stored.
- **Older build reading a newer list**: The added value is one more key in each
  entry, which a build that does not know it MUST be able to skip
  (`testAnOlderBuildStillReadsTheNewTabList`).
- **A one-page tab from an old list**: Its page is refused after the update and
  the person closes it by hand.
- **A last tab closed by the person on an engine that keeps its history**: The
  engine is reused, so if it still reports back history the blank tab counts as
  navigated again.
- **Two spellings of one address**: Addresses that differ only in the case of
  the scheme or host, or in a missing `/` path, MUST count as the same page.
- **A restored address that never loaded**: The store does not say whether a
  tab's address ever committed, so a restored one counts as held.
- **A rebuild during a redirect of the held page**: Accepted: the pane cannot
  tell the redirect from a link the person followed, so the tab counts as
  navigated once the redirect's page commits, and that page is refused
  (`testARebuildDuringARedirectOfTheTabsPageIsRefused`). Refusing is the safe
  side.
- **A page that replaces its own address while still loading**: Accepted: until
  the load ends, the new address cannot be told from a page the tab is on its way
  to. A tab rebuilt before then, or stored then and not again before a relaunch,
  counts as navigated. Refusing is the safe side.
- **The app quits during a redirect of the held page**: Accepted: the tab may be
  stored on the redirect's address, which cannot be told from a link the person
  followed, so it counts as navigated after the relaunch. Refusing is the safe
  side.
- **An address typed in an engine's own toolbar**: Before the tab's page has
  committed, the pane cannot tell it from a redirect of that page, so it counts
  only by the engine's own history.
- **A pane whose store keeps nothing**: A web browser window's tabs are not
  restored, so only the rule within one launch applies.
- **Concurrent access**: Not applicable: tabs and engines are used on the main
  actor alone.
- **Offline**: The page a restored tab holds fails to load and stays the page it
  holds, so going to another one through the pane makes the tab navigated once it
  commits.

## Configuration

| Option | Type | Default | Description |
|--------|------|---------|-------------|
| `closableByPage` | `Bool` argument of `openTab` | `false` | Marks the new tab as opened by a script. The extension host passes `true`. |
| `tabs[].hadHistory` | optional `Bool` in the pane state's `tabs` JSON | absent in older lists, read as `true` | Whether the tab counts as navigated. |

## Deep Linking

Not applicable: it defines no address.

## Localization

Not applicable: it shows no text.

## Accessibility Options

Not applicable: it draws nothing.

## Feature Flags

Not applicable: no flag guards it.

## Analytics

Not applicable: it sends no analytics event.

## Privacy

- **Data collected**: One yes-or-no value per tab. The pages the tab has been
  through are not stored by this rule.
- **Storage**: The pane's own state store, beside the tab's address and title.
- **Transmission**: None.
- **Retention**: As long as the tab is in the stored list.

## Logging

The pane's own event log, not the system log.

| Event | Channel | Decision | Detail |
|-------|---------|----------|--------|
| `close` | `navigation` | info | the page's host |
| `close-refused` | `navigation` | withheld | the page's host |

## Platform Notes

- **SwiftUI**: No view is involved. Keep the rule in the model that owns the
  tabs and store the value with each tab's `Codable` entry.
- **AppKit / UIKit**: `WebBrowserPaneViewController` in
  `WebBrowserPaneViewController.swift` holds the rule (`pageMayClose`), the
  request (`browserEngineDidRequestClose`) and the stored entry
  (`StoredBrowserTab`). `recordHistory` stores a tab as soon as it first counts as
  navigated; the engines report history changes through
  `browserEngineHistoryDidChange`. Every load the pane tells a tab to make goes through
  `startLoad`, which keeps it as `BrowserTab.requestedURL` until it commits or
  ends; `BrowserTab.committedURL` is what its engine has shown. WebKit reports a
  download's start and later asks where to save it, and Chromium only asks, so
  `navigationBecameDownload` runs on the one's start and the other's question.
  `isAnotherPage(_:)` compares an address
  with `BrowserTab.heldURL`: the commit asks it of the request and of what came,
  the stored entry of the address it stores. The end
  of a load is read from the engine's `loadingChanges`, because WebKit reports a
  stopped one to nobody else. `WKWebView.url` names a load's address, and each
  redirect's, before it commits, and goes back to the page shown when the load
  ends without one. WebKit's `webViewDidClose` only stops a
  page, which stays usable; Chromium has already destroyed its browser
  (`isClosedByPage`).
- **Compose**: Android's `WebView` reports the request through
  `WebChromeClient.onCloseWindow`; read `canGoBack` and `canGoForward`, and keep
  the value with the saved tab.
- **React/Web**: A web app cannot host another site's top-level page this way.
  An embedded frame's `window.close()` does nothing, so there is no rule to
  port.
- **WinUI 3**: `WebView2` raises `CoreWebView2.WindowCloseRequested`. Handle it
  by reading `CanGoBack` and `CanGoForward`, mark tabs made from
  `NewWindowRequested` as opened by a page, and remove the `TabViewItem` only
  when the rule allows it. Keep the value in the saved session, since a new
  `WebView2` starts with an empty history.

## Design Decisions

**Decision**: A page alone in its tab's history can close the tab, even one the
person opened.
**Rationale**: It is the HTML rule for a script-closable window, and it is what
an extension's or another app's "Close this tab" page needs.
**Approved**: pending

**Decision**: The navigated value is stored, and an entry without it counts as
navigated.
**Rationale**: A restored engine's history is empty, so without the value every
restored tab would look like a one-page tab. Nothing in an old entry says the
tab was not browsed through. Refusing wrongly costs the person one click;
closing wrongly loses a tab.
**Approved**: pending

**Decision**: A page counts as one the tab held when it commits, not when it is
asked for.
**Rationale**: The rule is about a tab that holds, and has always held, the one
page. A mistyped first address was never held, so correcting it leaves a
one-page tab.
**Approved**: pending

**Decision**: Who opened a tab is not stored.
**Rationale**: The restored pane loads the page itself, as after a rebuild. A
popup that held one page can still be closed by it.
**Approved**: pending

## Compliance

| Check | Status | Category |
|-------|--------|----------|
| should-separate-ui-logic-and-data ([adc.principle.separation-of-concerns](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/1357be12-5a58-4143-a570-849c114770c5)) | passed | Best practices |
| must-unit-test-business-logic ([adc.guideline.implementing.testing.testing](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/42220186-4305-45cd-8e7d-a8d1172b6fbd)) | partial | Best practices |
| must-not-log-pii ([adc.guideline.implementing.security.sensitive-data](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/22f1ca04-2d1d-4faf-8bf0-c6abcd60802c)) | passed | Security |

The rule is one function over a tab's opened-by flags and history, apart from
the engines that report the request. The tests named in the vectors
cover the rule, the relaunch and the log; the swap to an extension's page (007) has no test. The log holds the host, not the address.

## Change History

| Version | Date | Author | Summary |
|---------|------|--------|---------|
| 1.5.2 | 2027-01-01 | Mike Fullerton | Compliance cites guideline rules in place of the retired compliance checks |
| 1.5.1 | 2027-01-01 | Mike Fullerton | A download is taken once, so WebKit asking where to save it no longer undoes going back to the held page; a front tab's pane address goes when its own address is the download; a tab that shows its page stays not navigated |
| 1.5.0 | 2026-12-31 | Mike Fullerton | A tab whose page never loaded goes back to it when a load becomes a download, so the next page is refused after a relaunch |
| 1.4.0 | 2026-12-31 | Mike Fullerton | A tab stored on an address other than its page's counts as navigated whatever it was told to load, so a link followed while the page loads again is refused after a relaunch |
| 1.3.0 | 2026-12-31 | Mike Fullerton | Rebuilding part way through a redirect of the tab's page is refused again: carrying it over could let a page close a tab that had been through two |
| 1.2.0 | 2026-12-31 | Mike Fullerton | A load that ends without committing is forgotten at once, and a redirect of the tab's page survives a rebuild: three cases that wrongly refused a one-page tab |
| 1.1.0 | 2026-12-31 | Mike Fullerton | A page the tab held but its engine never showed counts: another page loaded in a restored or rebuilt tab makes it navigated |
| 1.0.0 | 2026-12-31 | Mike Fullerton | First version: the page-close rule as the code has it, with a tab's history stored so the rule outlives a relaunch |
