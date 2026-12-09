The names below (`partner`, `coding partner`, `attention item`, `code review`, `job`,
`codingPartner`, `partnerAttentionItems`, `partnerReviews`, `partnerJobs`,
`enabled`, `state`, `queued count`, `permission mode`, `allowed tools`, `kind`,
`text`, `reference`, `created by`, `creation date`, `modification date`,
`completion date`, `button`, `project name`, `project path`, `sha`, `branch`,
`subject`, `author name`, `commit date`, `summary`, `skip reason`, `start
date`, `finish date`, `session id`, `name`, `schedule`, `guidelines`, `built
in`, `step count`, `show partner`, `restart partner`, `new partner session`,
`clear partner transcript`, `purge done`, `begin discussion`, `resolve`,
`confirm`, `show session`, `open reference`, `show review`, `run job`) are the
AppleScript dictionary vocabulary this surface implements, its external
interface.

- **one-feature**: every element, property and command MUST come from the Coding Partner feature and its one sdef fragment, so an app composes all of it or none of it.
- **partner-enabled**: setting `enabled` MUST write the same setting Settings > Coding Partner > Enabled writes, so the partner starts or stops exactly as it does from Settings.
- **partner-state**: `state` MUST be the toolbar's state text; `queued count` the number of turns waiting.
- **permissions-refused**: reading or setting `permission mode` or `allowed tools` MUST fail with the scripting error `unsupported`, naming the property; nothing MUST change.
- **restart**: `restart partner` MUST run the toolbar's Restart (stop, apply guidelines, start) and answer the state after it; `new partner session` MUST forget the partner's session id first, as New Conversation does without its sheet.
- **clear-transcript**: `clear partner transcript` MUST empty the stored transcript and the chat showing it, and MUST keep the partner's session.
- **purge-done**: `purge done` MUST delete every done attention item and answer how many went; open items MUST stay.
- **attention-enumeration**: the application's attention items MUST be every item in the store, done ones included, read only.
- **attention-buttons**: `begin discussion`, `resolve` and `confirm` MUST run the card's own button through the window, with the controller's refusals (unknown item, wrong button, already answered) as script errors; `button` MUST name what the card shows.
- **discuss**: `begin discussion` MUST show the window with the quoted item in the composer and answer the quoted text.
- **reference**: `show session` MUST refuse an item naming no session; `open reference` MUST refuse an item with no reference.
- **reviews**: the application's code reviews MUST be every review in the store, read only; `show review` MUST show the window on the session that ran it.
- **jobs**: `make new job with properties {name:N}` MUST add a job of the script's own, and run it once at once when it is enabled with no schedule; `delete` MUST remove it; a built-in job MUST refuse `delete` and a new `name`.
- **schedule**: `schedule` MUST be 0 (run only when asked) or at least 60 seconds; anything else MUST fail and change nothing.
- **run-job**: `run job` MUST queue one run of an enabled job and answer the queued count; a disabled job MUST be refused.
- **never-foreground**: no read, write or command of this surface MUST bring the app forward.
- **main-actor**: every read, write and command MUST run on the main actor.
