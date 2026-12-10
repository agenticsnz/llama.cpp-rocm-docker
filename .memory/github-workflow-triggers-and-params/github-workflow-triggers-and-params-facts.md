# GitHub Workflow Triggers and Parameters - Fact File

## FINDING-2026-12-09-1

**Topic:** Triggers

**Observation:**
A workflow can be triggered by issue creation with `on: issues: types: [opened]`. Without `types`, every issues activity type triggers it, including `labeled` and `status_changed`. The `on` key has no label filter for this event; label selection is done with conditionals.

**Source:** [events: `issues`](https://docs.github.com/en/actions/reference/workflows-and-actions/events-that-trigger-workflows#issues); [events: `issues` (Important note)](https://docs.github.com/en/actions/reference/workflows-and-actions/events-that-trigger-workflows#issues)

**Date captured:** 2026-12-09

**Captured:** 2026-12-09 22:35

**Verified:** [VERIFIED on 2026-12-09 by https://docs.github.com/en/actions/reference/workflows-and-actions/events-that-trigger-workflows#issues] ([details](github-workflow-triggers-and-params-verification.md#finding-2026-12-09-1-verification))

---

## FINDING-2026-12-09-2

**Topic:** Triggers

**Observation:**
An `issues` workflow only runs if its file exists on the default branch, and `GITHUB_REF` and `GITHUB_SHA` point at the default branch. A copy of the workflow only on a release branch does not run for issue events.

**Source:** [events: `issues`](https://docs.github.com/en/actions/reference/workflows-and-actions/events-that-trigger-workflows#issues); [workflows: How workflows are triggered](https://docs.github.com/en/actions/concepts/workflows-and-actions/workflows#triggering-a-workflow)

**Date captured:** 2026-12-09

**Captured:** 2026-12-09 22:35

**Verified:** [VERIFIED on 2026-12-09 by https://docs.github.com/en/actions/reference/workflows-and-actions/events-that-trigger-workflows#issues] ([details](github-workflow-triggers-and-params-verification.md#finding-2026-12-09-2-verification))

---

## FINDING-2026-12-09-3

**Topic:** Labels

**Observation:**
A job-level `if` selects by label: `github.event.label.name` on `labeled` events, or `contains(github.event.issue.labels.*.name, 'x')` for the labels on the issue. A job whose condition is false is marked skipped.

**Source:** [trigger: Using conditionals](https://docs.github.com/en/actions/how-tos/write-workflows/choose-when-workflows-run/trigger-a-workflow#using-conditionals); [expressions: contains](https://docs.github.com/en/actions/reference/workflows-and-actions/expressions#contains); [syntax: `jobs.<job_id>.if`](https://docs.github.com/en/actions/reference/workflows-and-actions/workflow-syntax#jobsjob_idif)

**Date captured:** 2026-12-09

**Captured:** 2026-12-09 22:35

**Verified:** [VERIFIED on 2026-12-09 by https://docs.github.com/en/actions/how-tos/write-workflows/choose-when-workflows-run/trigger-a-workflow#using-conditionals] ([details](github-workflow-triggers-and-params-verification.md#finding-2026-12-09-3-verification))

---

## FINDING-2026-12-09-4

**Topic:** Labels

**Observation:**
Every workflow whose `on` values match an event gets a run, so several label-specific workflows each start and their `if` conditions decide which jobs execute. Runs are concurrent by default. The consulted pages state no ordering between different workflows and no precedence rule.

**Source:** [workflows: How workflows are triggered](https://docs.github.com/en/actions/concepts/workflows-and-actions/workflows#triggering-a-workflow); [concurrency: Using concurrency (default behavior)](https://docs.github.com/en/actions/how-tos/write-workflows/choose-when-workflows-run/control-workflow-concurrency)

**Date captured:** 2026-12-09

**Captured:** 2026-12-09 22:35

**Verified:** [VERIFIED on 2026-12-09 by https://docs.github.com/en/actions/concepts/workflows-and-actions/workflows#triggering-a-workflow] ([details](github-workflow-triggers-and-params-verification.md#finding-2026-12-09-4-verification))

---

## FINDING-2026-12-09-5

**Topic:** Labels

**Observation:**
A workflow listing both `opened` and `labeled` gets one run for the opening and one per label. Each additional label therefore adds a run.

**Source:** [syntax: Using activity types](https://docs.github.com/en/actions/reference/workflows-and-actions/workflow-syntax#using-activity-types)

**Date captured:** 2026-12-09

**Captured:** 2026-12-09 22:35

**Verified:** [VERIFIED on 2026-12-09 by https://docs.github.com/en/actions/reference/workflows-and-actions/workflow-syntax#using-activity-types] ([details](github-workflow-triggers-and-params-verification.md#finding-2026-12-09-5-verification))

---

## FINDING-2026-12-09-6

**Topic:** Issue forms

**Observation:**
Issue form `labels` are added automatically, but a label that does not exist in the repository is not added. Responses are converted to markdown in the issue body. Forms are only available from the default branch.

**Source:** [forms: Top-level syntax](https://docs.github.com/en/communities/using-templates-to-encourage-useful-issues-and-pull-requests/syntax-for-issue-forms#top-level-syntax); [forms: introduction](https://docs.github.com/en/communities/using-templates-to-encourage-useful-issues-and-pull-requests/syntax-for-issue-forms); [about: Issue templates](https://docs.github.com/en/communities/using-templates-to-encourage-useful-issues-and-pull-requests/about-issue-and-pull-request-templates)

**Date captured:** 2026-12-09

**Captured:** 2026-12-09 22:35

**Verified:** [VERIFIED on 2026-12-09 by https://docs.github.com/en/communities/using-templates-to-encourage-useful-issues-and-pull-requests/syntax-for-issue-forms#top-level-syntax] ([details](github-workflow-triggers-and-params-verification.md#finding-2026-12-09-6-verification))

---

## FINDING-2026-12-09-7

**Topic:** Parameters

**Observation:**
Issue data is available from `github.event.issue.*` and the triggering label from `github.event.label`. `${{ }}` expressions are substituted into a `run` script before the shell executes it, so untrusted values must go through `env:` (or an action input) and be used as quoted shell variables.

**Source:** [injection: Example of a script injection attack](https://docs.github.com/en/actions/concepts/security/script-injections#example-of-a-script-injection-attack); [secure: Use an intermediate environment variable](https://docs.github.com/en/actions/reference/security/secure-use#use-an-intermediate-environment-variable); [injection: Understanding the risk of script injections](https://docs.github.com/en/actions/concepts/security/script-injections#understanding-the-risk-of-script-injections); [hooks: issues, labeled](https://docs.github.com/en/webhooks/webhook-events-and-payloads#issues)

**Date captured:** 2026-12-09

**Captured:** 2026-12-09 22:35

**Verified:** [VERIFIED on 2026-12-09 by https://docs.github.com/en/actions/concepts/security/script-injections#example-of-a-script-injection-attack] ([details](github-workflow-triggers-and-params-verification.md#finding-2026-12-09-7-verification))

---

## FINDING-2026-12-09-8

**Topic:** Credentials

**Observation:**
GitHub creates a `GITHUB_TOKEN` for each job; no account password or stored user credential is needed for operations in the same repository. Each step that runs `gh` needs `GH_TOKEN` set, for example from `${{ secrets.GITHUB_TOKEN }}`. `gh` is preinstalled on GitHub-hosted runners.

**Source:** [token: About the `GITHUB_TOKEN`](https://docs.github.com/en/actions/concepts/security/github_token#about-the-github_token); [ghcli: Using GitHub CLI in workflows](https://docs.github.com/en/actions/how-tos/write-workflows/choose-what-workflows-do/use-github-cli); [env: gh environment](https://cli.github.com/manual/gh_help_environment)

**Date captured:** 2026-12-09

**Captured:** 2026-12-09 22:35

**Verified:** [VERIFIED on 2026-12-09 by https://docs.github.com/en/actions/concepts/security/github_token#about-the-github_token] ([details](github-workflow-triggers-and-params-verification.md#finding-2026-12-09-8-verification))

---

## FINDING-2026-12-09-9

**Topic:** Credentials

**Observation:**
The `permissions` key sets token access, and any permission not listed becomes `none` once one is listed. New personal-account repositories default to read-only `contents` and `packages` and do not allow workflows to create pull requests; the "Allow GitHub Actions to create and approve pull requests" setting controls the latter.

**Source:** [syntax: `permissions`](https://docs.github.com/en/actions/reference/workflows-and-actions/workflow-syntax#permissions); [reposettings: Configuring the default `GITHUB_TOKEN` permissions](https://docs.github.com/en/repositories/managing-your-repositorys-settings-and-features/enabling-features-for-your-repository/managing-github-actions-settings-for-a-repository#setting-the-permissions-of-the-github_token-for-your-repository); [reposettings: Preventing GitHub Actions from creating or approving pull requests](https://docs.github.com/en/repositories/managing-your-repositorys-settings-and-features/enabling-features-for-your-repository/managing-github-actions-settings-for-a-repository#preventing-github-actions-from-creating-or-approving-pull-requests)

**Date captured:** 2026-12-09

**Captured:** 2026-12-09 22:35

**Verified:** [VERIFIED on 2026-12-09 by https://docs.github.com/en/actions/reference/workflows-and-actions/workflow-syntax#permissions] ([details](github-workflow-triggers-and-params-verification.md#finding-2026-12-09-9-verification))

---

## FINDING-2026-12-09-10

**Topic:** Credentials

**Observation:**
Events caused with `GITHUB_TOKEN` do not start new workflow runs, except `workflow_dispatch`, `repository_dispatch`, and `pull_request` `opened`, `synchronize` or `reopened`, whose runs wait for approval. A push made with the token starts no `push` workflow. A GitHub App installation token or personal access token avoids this.

**Source:** [token: When `GITHUB_TOKEN` triggers workflow runs](https://docs.github.com/en/actions/concepts/security/github_token#when-github_token-triggers-workflow-runs); [token: When `GITHUB_TOKEN` triggers workflow runs](https://docs.github.com/en/actions/concepts/security/github_token#when-github_token-triggers-workflow-runs)

**Date captured:** 2026-12-09

**Captured:** 2026-12-09 22:35

**Verified:** [VERIFIED on 2026-12-09 by https://docs.github.com/en/actions/concepts/security/github_token#when-github_token-triggers-workflow-runs] ([details](github-workflow-triggers-and-params-verification.md#finding-2026-12-09-10-verification))

---

## FINDING-2026-12-09-11

**Topic:** Release branch

**Observation:**
`actions/checkout` fetches the ref that triggered the workflow unless `ref` is given, which for issue events is the default branch. `gh pr create` targets the default branch unless `--base` (or the `gh-merge-base` git config) is set.

**Source:** [checkout: README introduction](https://github.com/actions/checkout); [checkout: Checkout a different branch](https://github.com/actions/checkout#checkout-a-different-branch); [prc: gh pr create](https://cli.github.com/manual/gh_pr_create)

**Date captured:** 2026-12-09

**Captured:** 2026-12-09 22:35

**Verified:** [VERIFIED on 2026-12-09 by https://github.com/actions/checkout] ([details](github-workflow-triggers-and-params-verification.md#finding-2026-12-09-11-verification))

---

## FINDING-2026-12-09-12

**Topic:** Release branch

**Observation:**
Closing keywords in a pull request description link and close the issue only for pull requests on the default branch. A pull request into a release branch does not close the issue on merge.

**Source:** [link: Linking a pull request to an issue using a keyword](https://docs.github.com/en/issues/tracking-your-work-with-issues/using-issues/linking-a-pull-request-to-an-issue#linking-a-pull-request-to-an-issue-using-a-keyword); [link: About linked issues and pull requests](https://docs.github.com/en/issues/tracking-your-work-with-issues/using-issues/linking-a-pull-request-to-an-issue)

**Date captured:** 2026-12-09

**Captured:** 2026-12-09 22:35

**Verified:** [VERIFIED on 2026-12-09 by https://docs.github.com/en/issues/tracking-your-work-with-issues/using-issues/linking-a-pull-request-to-an-issue#linking-a-pull-request-to-an-issue-using-a-keyword] ([details](github-workflow-triggers-and-params-verification.md#finding-2026-12-09-12-verification))

---

## FINDING-2026-12-09-13

**Topic:** Credentials

**Observation:**
`actions/checkout` persists the token in local git config, so later `git push` is authenticated. Its README example sets `user.name` and `user.email` for `github-actions[bot]` before committing.

**Source:** [checkout: README introduction](https://github.com/actions/checkout); [checkout: Push a commit using the built-in token](https://github.com/actions/checkout#push-a-commit-using-the-built-in-token)

**Date captured:** 2026-12-09

**Captured:** 2026-12-09 22:35

**Verified:** [VERIFIED on 2026-12-09 by https://github.com/actions/checkout] ([details](github-workflow-triggers-and-params-verification.md#finding-2026-12-09-13-verification))

---
