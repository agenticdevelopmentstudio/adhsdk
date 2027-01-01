
| Check | Status | Category |
|-------|--------|----------|
| should-separate-ui-logic-and-data ([adc.principle.separation-of-concerns](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/1357be12-5a58-4143-a570-849c114770c5)) | passed | best-practices |
| must-unit-test-business-logic ([adc.guideline.implementing.testing.testing](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/42220186-4305-45cd-8e7d-a8d1172b6fbd)) | passed | best-practices |
| must-default-to-the-safest-option ([adc.principle.explicit-over-implicit](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/e114c41c-d203-454c-bc7c-cc128f6ebadd)) | partial | user-safety |

The namespace holds data and builds values; seeding, scheduling and storage live in the controller, coordinator and store, so separation of concerns passes. Tests assert the id list, the step names, the fix step's commit and no-push wording, the guidelines' tool names and range fallback, and the reset to default, and `PartnerJobDefaultsConformanceTests` (Core/Partner) covers all 17 vectors, including the other step fields, the 1800-second timer, the disabled default and the exact texts, so unit-test coverage passes. Known debt: the test `defaultsHaveTheTwoBuiltInJobs` asserts one job; its name is stale from before the general job was retired, and vector 001 follows its assertion. Safe defaults are partial: the job is disabled and the fix step never pushes, but the terminal step skips permission prompts by design.

