# Application suite: which permissions are shared

An application suite (`macOS/Features/ApplicationSuite/`) is a host app with
helper apps embedded at `Contents/Helpers/`. Each app is its own bundle with
its own bundle id and its own code signature. This page records, for each
permission the suite's Permissions panel shows, whether a grant made to one
app of the suite is in force in another app of the suite.

The record a program reads is `ApplicationSuitePermissionRecord`
(`packages/apple/AgenticDeveloperHubSDK/macOS/Features/ApplicationSuite/ApplicationSuitePermissionRecord.swift`).
The Permissions panel follows it: a permission marked shared goes under the
Shared card, a per-app one under the app's own card. A permission the panel
shows of a kind the record does not list counts as per-app; Automation of
any target is the Automation row.
`ApplicationSuitePermissionRecordTests` reads this page and fails when a row
here and an entry in the record disagree.

## The record

| Permission | Scope | Measured with | Reading after a grant to SampleSuite alone |
|---|---|---|---|
| Accessibility | per-app | `AXIsProcessTrustedWithOptions`, prompt off | SampleSuite `trusted=true`, SampleHelper `trusted=false`, SampleHelperTwo `trusted=false` |
| Notifications | per-app | `UNUserNotificationCenter.notificationSettings()` | SampleSuite `authorized`, SampleHelper and SampleHelperTwo `notDetermined` |
| Automation (iTerm2) | shared | `AEDeterminePermissionToAutomateTarget`, `askUserIfNeeded` false | `0` (granted) in all three |

Before any grant (2026-12-14) every sample app read Accessibility
`trusted=false`, Notifications `notDetermined` and Automation `-1744`
(consent not yet asked).

## How it was measured

- **When and where.** The no-grant baseline 2026-12-14, the grants and the
  readings after them 2026-12-18, both on macOS 27.2.1 (26B131).
- **Which apps.** The toolkit's sample suite only: the host
  `SampleSuite` (`com.agenticdevelopmentstudio.samplesuite`) and its helpers
  `SampleHelper` (`…samplesuite.samplehelper`) and `SampleHelperTwo`
  (`…samplesuite.samplehelpertwo`), the Debug build in
  `DerivedData/AgenticDeveloperHubSDK-<worktree>`. No Kitchen app and no
  installed app was read, and no TCC row of another app was read or changed.
- **How each app was started for a reading.** `open -g -n` with
  `APP_TEST_HOME=<scratch>`, `SAMPLE_SUITE_PROBE=1` and
  `-QuietWindowPresentation YES`, so each app is its own responsible process
  and macOS answers for its own code identity rather than the terminal's. The
  app was never activated and no window came forward. Each app was quit by
  pid afterwards.
- **How the state was read.** Each app read its own state, in its own
  process, through the sample probe's `permissions` command
  (`ApplicationSuitePermissionMeasurement`), which only checks and never
  prompts: Accessibility through `AXIsProcessTrustedWithOptions` with
  `AXTrustedCheckOptionPrompt` false; Notifications through
  `UNUserNotificationCenter.notificationSettings()`; Automation through
  `AEDeterminePermissionToAutomateTarget` with `askUserIfNeeded` false. The
  readings went to the probe's output file (`open --stdout`), never on
  screen.
- **A launch from a terminal does not count.** The same probe started
  directly from a shell reads `trusted=true` and Automation `0` (granted) in
  every app: macOS answers for the process responsible for it, the terminal,
  whose grants those are. Only the `open -g -n` readings above count.

## The grants

macOS takes these grants only from a person, so the owner made each one, to
the sample host alone, and the three apps were read afterwards as above.

- **Accessibility.** The owner's step was to grant Accessibility to the
  sample host `SampleSuite` alone. The host asked
  (`AXIsProcessTrustedWithOptions` with the prompt on, from its Permissions
  panel) and the owner switched it on in System Settings > Privacy &
  Security > Device Control and Data Access (Accessibility on earlier
  releases). With only the host's row on (the helpers' rows off), the host
  read `trusted=true` and each helper `trusted=false`: per-app.
- **Notifications.** The owner allowed SampleSuite's notifications through
  its Permissions walkthrough. The host read `authorized`, each helper
  `notDetermined`: per-app.
- **Automation (iTerm2).** The owner allowed SampleSuite to control iTerm
  when it asked, from its Permissions panel. In System Settings > Privacy &
  Security > Automation only SampleSuite is listed, and yet all three apps
  read `0` (granted): the host's consent is in force in the helpers embedded
  in its bundle, so Automation is shared.

**Automation of any target is shared**, not Automation of iTerm2 alone. macOS
files an Apple Events grant by the asking app, not the target: the grant is
the consent of the app that sends the events, and the helpers send them as
the host whose bundle holds them. Which app is the target changes the row in
the Automation pane, never which apps share it. So the record's one
Automation row, measured with iTerm2, stands for every target
(`ApplicationSuitePermissionRecord.entry(for:)` matches a permission by its
kind): an app that adds Automation of Terminal, as ADCode does, shows it in
the Shared card beside Automation (iTerm2), and `unlisted(in:)` reports no
Automation permission.

A grant was asked for from a copy of the host started in front for the
owner, the one time an app came forward, at the owner's request: a copy
held in the background (as the probe holds it) is never shown the
Notifications or Automation prompt, and macOS records no answer.

**A sample app needs two things before Automation can be asked at all**: an
`NSAppleEventsUsageDescription` in its Info.plist and, under the hardened
runtime, the `com.apple.security.automation.apple-events` entitlement.
Without them macOS refuses the request silently, with no prompt and no row
in the Automation pane, so the Permissions panel's Automation row could
never be granted. The sample suite's `project.yml` sets the usage string for
every sample app and each of its entitlements files carries the entitlement.

## Removing the grants

The grants stay on the owner's Mac until the owner removes them: select the
sample app in its pane and click **−**, or, for Accessibility,
`tccutil reset Accessibility com.agenticdevelopmentstudio.samplesuite`,
always with the sample bundle id and never with no bundle id.
