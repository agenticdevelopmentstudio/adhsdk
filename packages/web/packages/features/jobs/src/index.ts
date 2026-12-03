"use client";

// @adh-sdk/jobs: the Jobs panes and topic sets. The topic sets are also at `@adh-sdk/jobs/topics`,
// a plain-data entry a server-rendered layout can import.

export { JobsPane, type JobsPaneProps } from "./JobsPane";
export { JobPane, type JobPaneProps } from "./JobPane";
export { JobRunPane, type JobRunPaneProps } from "./JobRunPane";
export { JobTemplatesPane, type JobTemplatesPaneProps } from "./JobTemplatesPane";
export { JobTemplatePane, type JobTemplatePaneProps } from "./JobTemplatePane";
export { JobEnvironmentsPane, type JobEnvironmentsPaneProps } from "./JobEnvironmentsPane";
export { JobStatusPane, type JobStatusPaneProps } from "./JobStatusPane";
export type { JobsOpen, JobsOwnerProps } from "./job-ui";
export { jobsTopics, jobsProductAdminTopics, type JobsTopic } from "./jobs-topics";

// The Jobs pane's first reads, one definition each, and the idle warmer built on them.
export {
  jobInstancesQuery,
  jobCatalogQuery,
  jobRecentRunsQuery,
  warmJobsFor,
} from "./first-read";
