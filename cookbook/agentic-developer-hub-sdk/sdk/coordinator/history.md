
| Version | Date | Author | Summary |
|---------|------|--------|---------|
| 1.0.0 | 2026-09-23 | Mike Fullerton | Initial creation |
| 1.0.1 | 2026-09-24 | Mike Fullerton | Phase 6 lint: re-audited open-question markers against the marker rules; kept markers are one-line named bullets. |
| 1.0.2 | 2026-09-25 | Mike Fullerton | Fixed pcc-006 to match throwing-close test; noted clean-close emits no transportError. |
| 1.0.3 | 2026-11-14 | Mike Fullerton | Rewrote mechanism requirements as observable guarantees, moved the two open-question analyses into pending Design Decisions, renumbered test vectors to match the tests, added a Verification column and linked persona-chat. |
| 2.0.0 | 2026-11-29 | Mike Fullerton | Add persona device tools (deviceID, deviceTools, device_tool_call handling and tool_results post) and the PersonaChatCredentials initializer. destroy() now also cancels running device tools, which the turn control owns, and a tool that finishes after destroy() posts nothing. |
| 2.1.0 | 2026-11-29 | Mike Fullerton | Adds device_delegate: DeviceDelegateCall, DeviceDelegateAnswer with usage, the deviceDelegate option, requirements device-delegate-dispatch, -no-handler, -result-post and vectors pcc-043 to pcc-046. |
| 2.1.1 | 2027-01-01 | Mike Fullerton | Compliance cites guideline rules in place of the retired compliance checks |
