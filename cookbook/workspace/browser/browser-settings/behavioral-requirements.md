
- **topic-order**: The browser settings container MUST list its topics in
  exactly this order: General, Behavior, Appearance, Privacy and Security,
  Downloads, Extensions, then the Chrome engine's topics when that engine is
  compiled in, then, in the app's Settings window only, Developer, then
  Reset. A pane's settings sheet MUST NOT list Developer.
- **removed-topics**: The browser settings container MUST NOT list a topic
  titled "History", "Cookies", "Media and Permissions" or "Safari".
- **keys-never-change**: The browser settings container MUST bind every control
  that moves to a new topic to the same setting key it used before the move;
  only its topic and group change. A new setting key MUST start with
  `browser.`; the one exception is the pane migration marker of
  `user-agent-choice`, which MUST stay outside that prefix so a pane's
  "Use Global Settings" never drops it.
- **general-topic-contents**: The General topic MUST hold a User Agent group
  (the user agent picker, the string in use, and the custom user agent field
  shown only while Custom is chosen) and a Media group with "Allow AirPlay",
  and nothing else. "Allow Web Inspector" MUST NOT appear in any topic: it is
  Developer Mode in the Developer topic, over the same key.
- **user-agent-choice**: The user agent picker MUST offer Safari's string
  (first, and the default), the app's own and Custom, and a Safari pane MUST
  always send the chosen string, so by default a pane sends exactly what the
  installed Safari sends. The app's own is `Mozilla/5.0 (Macintosh; Intel Mac OS X 10_15_7)
  AppleWebKit/605.1.15 (KHTML, like Gecko) <App>/<version> Version/<Safari
  version> Safari/605.1.15`, `<App>/<version>` the running bundle's
  `CFBundleName` and `CFBundleShortVersionString`, and `<Safari version>` read
  from `/Applications/Safari.app/Contents/Info.plist`, or when that cannot be
  read from the App cryptex's
  `/System/Cryptexes/App/System/Applications/Safari.app/Contents/Info.plist`,
  never spelled in code (left out with its `Version/` when neither can be
  read). Safari's is
  the same without `<App>/<version>`. Custom sends its text as typed, or
  Safari's while the text is empty or only whitespace. A choice stored in
  any layer of a pane's store (its own or the global one) decides; with no
  choice stored in any layer, non-empty custom text in the global store
  (set before the picker existed) reads as Custom, and a pane's own custom
  text is not consulted. A pane
  whose saved state holds non-empty custom text from before the picker and
  no choice of its own MUST get its own Custom choice once, when its store
  is made, so it keeps sending that text after the Settings window stores a
  choice; a marker outside the `browser.` keys records that this ran, so a
  choice the person later reverts in the pane's sheet is never put back,
  and the pane then follows the global choice (Safari's when the global
  store holds neither a choice nor custom text); its custom-text override
  is a separate pane setting with its own "Use Global Setting", so while the
  global choice is Custom the pane sends its own text until that is reverted
  too. The string in use MUST be shown under the picker, and a change
  applies to the next page load. A Chrome pane sends Chromium's own unless
  Custom is chosen with text, and its sheet MUST show that ("Chromium's own
  user agent", or the custom text).
- **behavior-topic-contents**: The Behavior topic MUST hold, in this order,
  "Open sites in tabs", "Enable JavaScript", "Block pop-up windows", the home
  page address, and a Playback group with "Autoplay".
- **open-sites-in-tabs-rename**: The control that makes File › New over a web
  browser window open a tab MUST be titled "Open sites in tabs" (it was
  "“New” opens tabs") and MUST keep the key `browser.new_opens_tabs`.
- **open-sites-in-tabs-app-only**: The Behavior topic MUST show "Open sites in
  tabs" only in the app's Settings window, never in a pane's settings sheet, because it governs a
  window's New command, not a pane.
- **appearance-topic-contents**: The Appearance topic MUST hold "Zoom",
  "Minimum font size" and the browser pane's tab position override row.
- **privacy-security-title**: The topic that was titled "Privacy" MUST be
  titled "Privacy and Security".
- **privacy-security-existing-groups-first**: The Privacy and Security topic
  MUST keep its existing groups (General, Input, Focus and visibility, Coding
  Partner, Agent Privacy, Storage, Scripts) in their existing order, before any
  group added by this ingredient.
- **privacy-security-added-groups**: The Privacy and Security topic MUST hold,
  after its existing groups, in this order, a Cookies group ("Accept cookies",
  "Private browsing"), a Camera and Microphone group ("When a page asks"), a
  Protection group ("Warn about fraudulent websites", "Upgrade known sites to
  HTTPS", "Lockdown Mode"), a Site Data group, and a History group.
- **manage-site-data-button**: The Site Data group MUST hold a single "Manage
  Site Data…" button, with identifier `settings.browser.site-data.manage`, and
  MUST NOT show the site data table inline.
- **site-data-window**: The Manage Site Data… button MUST open a window titled "Site
  Data — <jar>", where <jar> names the jar it acts on ("Shared by all browser
  panes", "Shared within this worktree", "This pane only", or private
  browsing), that is modal to the application, resizable and movable by the
  user, and holds the site data table (columns Site and Data) with a remove (−)
  control, "Remove All…", "Refresh" and "Done". Remove All…'s confirmation MUST
  name the same jar.
- **site-data-window-scope**: The Site Data window MUST, in the app's Settings
  window, list the global jar's site data; in a pane's settings sheet it MUST list
  the site data of the jar the sheet's Storage (and Private browsing) setting
  names when the button is pressed — the store that pane's page uses while the
  setting is unchanged, and the jar it names after a change made in the same
  sheet, never the jar the sheet opened on.
- **history-group-contents**: The History group MUST hold "Record history",
  "Keep visits for" and "Agent can see history", in that order; "Keep visits
  for" MUST appear only in the app's Settings window, since the visit store is
  one for the whole app.
- **history-recording-gate**: The history recording gate MUST let a browser pane
  record a visit only when
  recording is on (`browser.records_history`) and private browsing is off for
  that pane; every visit the pane records MUST pass through this one gate.
- **agent-history-access-choices**: The "Agent can see history" row MUST offer exactly
  three choices, "All history", "Current tab only" and "None", stored under the
  key `browser.agent.history_access`, and MUST default to "None".
- **agent-history-access-pane-override**: The "Agent can see history" row MUST be
  overridable per browser pane through the pane's layered settings, showing the
  override marker and "Use Global Setting" as every pane-overridable row does;
  its key MUST NOT be global-only.
- **agent-history-access-gates-tool**: The effective value of "Agent can see
  history" for the pane an agent is driving MUST be the value that decides what
  the agent's history tool may return; with "None" the tool MUST be refused.
- **keywords-follow-controls**: The browser settings container MUST give each
  topic search keywords that include the title of every control it holds, so a control that moved is found by sidebar
  search under its new topic.
- **container-keywords-union**: The container's search keywords MUST be the
  union of the keywords of every topic it lists, available before any topic
  has been opened.
- **every-browser-key-has-a-home**: The browser settings container MUST show
  every key in the browser settings key list by a row in some topic it lists; a key belonging to
  an engine whose topics are compiled out MUST be shown by that engine's
  topics when they are compiled in.
- **downloads-and-reset-unchanged**: The Downloads and Reset topics MUST keep
  their existing contents.
- **buttons-have-tooltips**: The browser settings container MUST give every
  button this ingredient adds or moves ("Manage Site Data…", the Site Data window's
  −, "Remove All…", "Refresh", "Done") a tooltip.
- **no-inline-help-labels**: The topics MUST NOT add explanatory or empty-state
  text to their views for the moved or new controls; explanation of what a
  control does MUST go in the topic's help content.
- **toolbar-buttons-have-tooltips**: A browser pane MUST give every button in
  its toolbar rows (the address row, the privacy toolbar, the tab strip's
  new-tab and close buttons, and a Safari pane's extension buttons) a
  non-empty tooltip that names the button's action ("Reload Page"), not its
  symbol; an extension's button with no label of its own MUST fall back to
  the extension's name, then to a generic action name.
- **help-covers-regrouped-topics**: The Behavior, Appearance and Privacy and
  Security topics MUST each have help content with one topic per group they
  show in that scope. A topic for a group the scope does not show MUST be
  left out, unless it is a "where to find it" topic for a control only
  another scope shows, which MUST name where that control lives (the
  Settings window's Tab Position topic names the pane's settings sheet); the
  History help MUST say that the visits are seen and cleared from Browser ▸
  Show History, and, when the app or pane has no history store, MUST say
  that nothing is recorded whatever "Record history" says (the History group
  MUST NOT say it under the checkbox); "Agent can see history" MUST have a
  help topic of its own.
- **agent-privacy-open-secrets**: The agent privacy group MUST offer an Open Secrets… button that opens the Secrets window, and MUST NOT itself authenticate or show the testing words, which belong to Settings > Features > Secrets.
- **top-level-topics**: A browser app whose settings are the browser's MUST
  be able to list the topics as panels of its Settings window's own sidebar,
  in the order the host gives, with the same controls and accessibility
  identifiers each shows as a topic of the container, and no "Web Browser"
  panel. The Developer and Reset panels MUST be handed out apart from the
  others so the host can put its own panels between them.
- **developer-mode**: The Developer topic MUST show, as its first control and
  above its groups, a "Developer Mode" checkbox with identifier
  `settings.developer.mode`, bound to `browser.web_inspector_enabled` (the
  key "Allow Web Inspector" used), off by default. While it is on a Safari
  pane's web view MUST be inspectable (`isInspectable`), and while it is off
  MUST NOT be. Developer Mode is global only: it MUST NOT appear in a pane's
  settings sheet.
- **developer-settings-global-only**: Developer Mode
  (`browser.web_inspector_enabled`) and "Allow JavaScript from Smart Search
  field" (`browser.developer.allows_javascript_from_address_bar`) MUST be
  set for every pane at once, from the Developer topic only. A pane's
  settings store MUST drop any saved override of either key when it is
  made, so a pane that saved one (when "Allow Web Inspector" was a row of
  its sheet) reads the global value and follows its changes; it MUST leave
  every other override alone.
- **developer-groups**: After Developer Mode, the Developer topic MUST hold,
  in this order: Automation ("Allow remote automation and external agents",
  "Allow JavaScript from Smart Search field", "Allow JavaScript from Apple
  Events"); Compatibility ("Disable site-specific quirks"); Security
  ("Disable local file restrictions", "Disable cross-origin restrictions");
  Privacy ("Enable Intelligent Tracking Prevention debug mode", "Enable
  Private Click Measurement debug mode"); Extensions ("Allow unsigned
  extensions", then a button "Add Temporary Extension…"). Every control in the
  topic MUST have an identifier `settings.developer.<slug>`.
- **developer-deferred-items**: "Allow remote automation and external
  agents", "Allow JavaScript from Apple Events", "Disable site-specific
  quirks", "Disable local file restrictions", "Disable cross-origin
  restrictions", "Enable Intelligent Tracking Prevention debug mode", "Enable
  Private Click Measurement debug mode" and "Allow unsigned extensions" MUST
  be shown off and disabled, and MUST read and write no setting.
- **javascript-from-address-bar**: "Allow JavaScript from Smart Search field"
  MUST be bound to `browser.developer.allows_javascript_from_address_bar`,
  off by default. Every `javascript:` entry typed in a pane's address bar
  MUST take the script path and MUST NOT be loaded as an address. While the
  setting is on and the pane's JavaScript (`browser.javascript_enabled`,
  Behavior > "Enable JavaScript") is on, the entry MUST run its script,
  percent-decoded, in the page in front, in the page's own world, and the
  address bar MUST show the page's address again. While the setting is off,
  or the pane's JavaScript is off, the entry MUST run nothing, load nothing
  and stay in the field. An empty script (`javascript:`, `javascript:%20`)
  MUST run nothing and load nothing. It MUST NOT change how a `javascript:`
  URL that reaches the pane any other way is handled.
- **add-temporary-extension**: "Add Temporary Extension…" MUST ask for a
  folder and load the unpacked extension in it into the global profile for
  the rest of the run, never adding it to the extension library; a folder
  with no valid manifest MUST show an error and load nothing. Where web
  extensions do not run the button MUST be disabled.
