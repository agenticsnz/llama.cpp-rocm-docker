# GitHub Workflow Triggers and Parameters - Verification

### FINDING-2026-12-09-1 Verification

**Date Verified:** 2026-12-09
**Source:** https://docs.github.com/en/actions/reference/workflows-and-actions/events-that-trigger-workflows
**Source Publication Date:** current (continuously updated; fetched 2026-12-09)
**Method:** WebFetch (curl of the live page); same-session check by the researching agent, not an independent sub-agent
**Status:** VERIFIED

**Claims Verified:**
- Observation matches the quoted passages below.

**Evidence:**

> By default, all activity types trigger workflows that run on this event. You can limit your workflow runs to specific activity types using the `types` keyword.

Source section/location: [`issues`](https://docs.github.com/en/actions/reference/workflows-and-actions/events-that-trigger-workflows#issues)

> Workflows that use the `issues` event without `types` also run for `status_changed`.

Source section/location: [`issues` (Important note)](https://docs.github.com/en/actions/reference/workflows-and-actions/events-that-trigger-workflows#issues)

### FINDING-2026-12-09-2 Verification

**Date Verified:** 2026-12-09
**Source:** https://docs.github.com/en/actions/reference/workflows-and-actions/events-that-trigger-workflows
**Source Publication Date:** current (continuously updated; fetched 2026-12-09)
**Method:** WebFetch (curl of the live page); same-session check by the researching agent, not an independent sub-agent
**Status:** VERIFIED

**Claims Verified:**
- Observation matches the quoted passages below.

**Evidence:**

> This event will only trigger a workflow run if the workflow file exists on the default branch.

Source section/location: [`issues`](https://docs.github.com/en/actions/reference/workflows-and-actions/events-that-trigger-workflows#issues)

> Each workflow run will use the version of the workflow that is present in the associated commit SHA or Git ref of the event.

Source section/location: [How workflows are triggered](https://docs.github.com/en/actions/concepts/workflows-and-actions/workflows#triggering-a-workflow)

### FINDING-2026-12-09-3 Verification

**Date Verified:** 2026-12-09
**Source:** https://docs.github.com/en/actions/how-tos/write-workflows/choose-when-workflows-run/trigger-a-workflow
**Source Publication Date:** current (continuously updated; fetched 2026-12-09)
**Method:** WebFetch (curl of the live page); same-session check by the researching agent, not an independent sub-agent
**Status:** VERIFIED

**Claims Verified:**
- Observation matches the quoted passages below.

**Evidence:**

> if: github.event.label.name == 'bug'

Source section/location: [Using conditionals](https://docs.github.com/en/actions/how-tos/write-workflows/choose-when-workflows-run/trigger-a-workflow#using-conditionals)

> `contains(github.event.issue.labels.*.name, 'bug')` returns `true` if the issue related to the event has a label "bug".

Source section/location: [contains](https://docs.github.com/en/actions/reference/workflows-and-actions/expressions#contains)

> Otherwise, the job will be marked as *skipped*.

Source section/location: [`jobs.<job_id>.if`](https://docs.github.com/en/actions/reference/workflows-and-actions/workflow-syntax#jobsjob_idif)

### FINDING-2026-12-09-4 Verification

**Date Verified:** 2026-12-09
**Source:** https://docs.github.com/en/actions/concepts/workflows-and-actions/workflows
**Source Publication Date:** current (continuously updated; fetched 2026-12-09)
**Method:** WebFetch (curl of the live page); same-session check by the researching agent, not an independent sub-agent
**Status:** VERIFIED

**Claims Verified:**
- Observation matches the quoted passages below.

**Evidence:**

> A workflow run is triggered for any workflows that have `on:` values that match the triggering event.

Source section/location: [How workflows are triggered](https://docs.github.com/en/actions/concepts/workflows-and-actions/workflows#triggering-a-workflow)

> The default behavior of GitHub Actions is to allow multiple jobs or workflow runs to run concurrently.

Source section/location: [Using concurrency (default behavior)](https://docs.github.com/en/actions/how-tos/write-workflows/choose-when-workflows-run/control-workflow-concurrency)

### FINDING-2026-12-09-5 Verification

**Date Verified:** 2026-12-09
**Source:** https://docs.github.com/en/actions/reference/workflows-and-actions/workflow-syntax
**Source Publication Date:** current (continuously updated; fetched 2026-12-09)
**Method:** WebFetch (curl of the live page); same-session check by the researching agent, not an independent sub-agent
**Status:** VERIFIED

**Claims Verified:**
- Observation matches the quoted passages below.

**Evidence:**

> If an issue with two labels is opened, three workflow runs will start: one for the issue opened event and two for the two issue labeled events.

Source section/location: [Using activity types](https://docs.github.com/en/actions/reference/workflows-and-actions/workflow-syntax#using-activity-types)

### FINDING-2026-12-09-6 Verification

**Date Verified:** 2026-12-09
**Source:** https://docs.github.com/en/communities/using-templates-to-encourage-useful-issues-and-pull-requests/syntax-for-issue-forms
**Source Publication Date:** current (continuously updated; fetched 2026-12-09)
**Method:** WebFetch (curl of the live page); same-session check by the researching agent, not an independent sub-agent
**Status:** VERIFIED

**Claims Verified:**
- Observation matches the quoted passages below.

**Evidence:**

> Labels that will automatically be added to issues created with this template. If a label does not already exist in the repository, it will not be automatically added to the issue.

Source section/location: [Top-level syntax](https://docs.github.com/en/communities/using-templates-to-encourage-useful-issues-and-pull-requests/syntax-for-issue-forms#top-level-syntax)

> their responses for each input are converted to markdown and added to the body of an issue.

Source section/location: [introduction](https://docs.github.com/en/communities/using-templates-to-encourage-useful-issues-and-pull-requests/syntax-for-issue-forms)

> Issue templates are stored on the repository's default branch

Source section/location: [Issue templates](https://docs.github.com/en/communities/using-templates-to-encourage-useful-issues-and-pull-requests/about-issue-and-pull-request-templates)

### FINDING-2026-12-09-7 Verification

**Date Verified:** 2026-12-09
**Source:** https://docs.github.com/en/actions/concepts/security/script-injections
**Source Publication Date:** current (continuously updated; fetched 2026-12-09)
**Method:** WebFetch (curl of the live page); same-session check by the researching agent, not an independent sub-agent
**Status:** VERIFIED

**Claims Verified:**
- Observation matches the quoted passages below.

**Evidence:**

> Before the shell script is run, the expressions inside `${{ }}` are evaluated and then substituted with the resulting values

Source section/location: [Example of a script injection attack](https://docs.github.com/en/actions/concepts/security/script-injections#example-of-a-script-injection-attack)

> For inline scripts, the preferred approach to handling untrusted input is to set the value of the expression to an intermediate environment variable.

Source section/location: [Use an intermediate environment variable](https://docs.github.com/en/actions/reference/security/secure-use#use-an-intermediate-environment-variable)

> These contexts typically end with `body`, `default_branch`, `email`, `head_ref`, `label`, `message`, `name`, `page_name`,`ref`, and `title`.

Source section/location: [Understanding the risk of script injections](https://docs.github.com/en/actions/concepts/security/script-injections#understanding-the-risk-of-script-injections)

> A label was added to an issue.

Source section/location: [issues, labeled](https://docs.github.com/en/webhooks/webhook-events-and-payloads#issues)

### FINDING-2026-12-09-8 Verification

**Date Verified:** 2026-12-09
**Source:** https://docs.github.com/en/actions/concepts/security/github_token
**Source Publication Date:** current (continuously updated; fetched 2026-12-09)
**Method:** WebFetch (curl of the live page); same-session check by the researching agent, not an independent sub-agent
**Status:** VERIFIED

**Claims Verified:**
- Observation matches the quoted passages below.

**Evidence:**

> At the start of each workflow job, GitHub automatically creates a unique `GITHUB_TOKEN` secret to use in your workflow.

Source section/location: [About the `GITHUB_TOKEN`](https://docs.github.com/en/actions/concepts/security/github_token#about-the-github_token)

> GitHub CLI is preinstalled on all GitHub-hosted runners. For each step that uses GitHub CLI, you must set an environment variable called `GH_TOKEN` to a token with the required scopes.

Source section/location: [Using GitHub CLI in workflows](https://docs.github.com/en/actions/how-tos/write-workflows/choose-what-workflows-do/use-github-cli)

> GH_TOKEN, GITHUB_TOKEN (in order of precedence): an authentication token

Source section/location: [gh environment](https://cli.github.com/manual/gh_help_environment)

### FINDING-2026-12-09-9 Verification

**Date Verified:** 2026-12-09
**Source:** https://docs.github.com/en/actions/reference/workflows-and-actions/workflow-syntax
**Source Publication Date:** current (continuously updated; fetched 2026-12-09)
**Method:** WebFetch (curl of the live page); same-session check by the researching agent, not an independent sub-agent
**Status:** VERIFIED

**Claims Verified:**
- Observation matches the quoted passages below.

**Evidence:**

> If you specify the access for any of these permissions, all of those that are not specified are set to `none`.

Source section/location: [`permissions`](https://docs.github.com/en/actions/reference/workflows-and-actions/workflow-syntax#permissions)

> `GITHUB_TOKEN` only has read access for the `contents` and `packages` scopes.

Source section/location: [Configuring the default `GITHUB_TOKEN` permissions](https://docs.github.com/en/repositories/managing-your-repositorys-settings-and-features/enabling-features-for-your-repository/managing-github-actions-settings-for-a-repository#setting-the-permissions-of-the-github_token-for-your-repository)

> By default, when you create a new repository in your personal account, workflows are not allowed to create or approve pull requests.

Source section/location: [Preventing GitHub Actions from creating or approving pull requests](https://docs.github.com/en/repositories/managing-your-repositorys-settings-and-features/enabling-features-for-your-repository/managing-github-actions-settings-for-a-repository#preventing-github-actions-from-creating-or-approving-pull-requests)

### FINDING-2026-12-09-10 Verification

**Date Verified:** 2026-12-09
**Source:** https://docs.github.com/en/actions/concepts/security/github_token
**Source Publication Date:** current (continuously updated; fetched 2026-12-09)
**Method:** WebFetch (curl of the live page); same-session check by the researching agent, not an independent sub-agent
**Status:** VERIFIED

**Claims Verified:**
- Observation matches the quoted passages below.

**Evidence:**

> events triggered by the `GITHUB_TOKEN` will not create a new workflow run, with the following exceptions

Source section/location: [When `GITHUB_TOKEN` triggers workflow runs](https://docs.github.com/en/actions/concepts/security/github_token#when-github_token-triggers-workflow-runs)

> the resulting `pull_request` event creates workflow runs in an **approval-required** state.

Source section/location: [When `GITHUB_TOKEN` triggers workflow runs](https://docs.github.com/en/actions/concepts/security/github_token#when-github_token-triggers-workflow-runs)

### FINDING-2026-12-09-11 Verification

**Date Verified:** 2026-12-09
**Source:** https://github.com/actions/checkout
**Source Publication Date:** current (continuously updated; fetched 2026-12-09)
**Method:** WebFetch (curl of the live page); same-session check by the researching agent, not an independent sub-agent
**Status:** VERIFIED

**Claims Verified:**
- Observation matches the quoted passages below.

**Evidence:**

> Only a single commit is fetched by default, for the ref/SHA that triggered the workflow.

Source section/location: [README introduction](https://github.com/actions/checkout)

> ref: my-branch

Source section/location: [Checkout a different branch](https://github.com/actions/checkout#checkout-a-different-branch)

> If not configured, the repository's default branch will be used.

Source section/location: [gh pr create](https://cli.github.com/manual/gh_pr_create)

### FINDING-2026-12-09-12 Verification

**Date Verified:** 2026-12-09
**Source:** https://docs.github.com/en/issues/tracking-your-work-with-issues/using-issues/linking-a-pull-request-to-an-issue
**Source Publication Date:** current (continuously updated; fetched 2026-12-09)
**Method:** WebFetch (curl of the live page); same-session check by the researching agent, not an independent sub-agent
**Status:** VERIFIED

**Claims Verified:**
- Observation matches the quoted passages below.

**Evidence:**

> The pull request **must be** on the default branch.

Source section/location: [Linking a pull request to an issue using a keyword](https://docs.github.com/en/issues/tracking-your-work-with-issues/using-issues/linking-a-pull-request-to-an-issue#linking-a-pull-request-to-an-issue-using-a-keyword)

> When you merge a linked pull request into the **default branch** of a repository, its linked issue is automatically closed.

Source section/location: [About linked issues and pull requests](https://docs.github.com/en/issues/tracking-your-work-with-issues/using-issues/linking-a-pull-request-to-an-issue)

### FINDING-2026-12-09-13 Verification

**Date Verified:** 2026-12-09
**Source:** https://github.com/actions/checkout
**Source Publication Date:** current (continuously updated; fetched 2026-12-09)
**Method:** WebFetch (curl of the live page); same-session check by the researching agent, not an independent sub-agent
**Status:** VERIFIED

**Claims Verified:**
- Observation matches the quoted passages below.

**Evidence:**

> The auth token is persisted in the local git config. This enables your scripts to run authenticated git commands.

Source section/location: [README introduction](https://github.com/actions/checkout)

> git config user.name "github-actions[bot]"

Source section/location: [Push a commit using the built-in token](https://github.com/actions/checkout#push-a-commit-using-the-built-in-token)

### Activity type

**Date Verified:** 2026-12-09
**Sources Checked:**
- https://docs.github.com/en/actions/reference/workflows-and-actions/workflow-syntax#onevent_nametypes

**Method:** WebFetch
**Status:** VERIFIED

> Use `on.<event_name>.types` to define the type of activity that will trigger a workflow run.

### GITHUB_TOKEN

**Date Verified:** 2026-12-09
**Sources Checked:**
- https://docs.github.com/en/actions/concepts/security/github_token#about-the-github_token

**Method:** WebFetch
**Status:** VERIFIED

> The `GITHUB_TOKEN` secret is a GitHub App installation access token.

### Issue form

**Date Verified:** 2026-12-09
**Sources Checked:**
- https://docs.github.com/en/communities/using-templates-to-encourage-useful-issues-and-pull-requests/syntax-for-issue-forms

**Method:** WebFetch
**Status:** VERIFIED

> You can create custom issue forms by adding a YAML form definition file to the `/.github/ISSUE_TEMPLATE` folder
