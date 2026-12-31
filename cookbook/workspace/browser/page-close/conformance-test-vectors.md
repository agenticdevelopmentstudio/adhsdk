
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

