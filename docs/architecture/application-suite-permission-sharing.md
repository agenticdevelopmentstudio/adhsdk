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
shows that the record does not list counts as per-app.
`ApplicationSuitePermissionRecordTests` reads this page and fails when a row
here and an entry in the record disagree.

## The record

| Permission | Scope | Measured with | Reading in each sample app |
|---|---|---|---|
| Accessibility | per-app | `AXIsProcessTrustedWithOptions`, prompt off | SampleSuite `trusted=false`, SampleHelper `trusted=false`, SampleHelperTwo `trusted=false` |
| Notifications | per-app | `UNUserNotificationCenter.notificationSettings()` | `notDetermined` in all three |
| Automation (iTerm2) | per-app | `AEDeterminePermissionToAutomateTarget`, `askUserIfNeeded` false | `-1744` (consent not yet asked) in all three |

## How it was measured

- **When and where.** 2026-12-14, macOS 27.2.1 (26B131).
- **Which apps.** The toolkit's sample suite only: the host
  `SampleSuite` (`com.agenticdevelopmentstudio.samplesuite`) and its helpers
  `SampleHelper` (`…samplesuite.samplehelper`) and `SampleHelperTwo`
  (`…samplesuite.samplehelpertwo`), the Debug build in
  `DerivedData/AgenticDeveloperHubSDK-<worktree>`. No Kitchen app and no
  installed app was read, and no TCC row of another app was read or changed.
- **How each app was started.** `open -g -n` with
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

## What the readings show, and the step left to the owner

The readings are the state before any grant: no sample app holds any of the
three permissions. Whether a grant to one app crosses to another needs one
grant made to one app and the others read afterwards. macOS takes all three
grants only from a person: Accessibility in System Settings > Privacy &
Security > Accessibility, Notifications and Automation from the app's own
system prompt. Those grants were not made, and System Settings was not
driven by automation.

Each scope is marked per-app because macOS files every one of these grants
under the requesting app's own identity (its bundle id and code signature),
and a helper has a bundle id and signature of its own, different from the
host's.

The owner's step, which would confirm the record: grant Accessibility to the
sample host `SampleSuite` alone, start the three sample apps with
`open -g -n` as above, and read the probe's `permissions` lines. A helper that
reads `trusted=true` would move Accessibility to shared in
`ApplicationSuitePermissionRecord` and in the table above. Afterwards,
remove only the sample's grant with
`tccutil reset Accessibility com.agenticdevelopmentstudio.samplesuite`,
always with the sample bundle id and never with no bundle id.
