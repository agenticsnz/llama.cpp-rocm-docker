## Activity type

**Captured:** 2026-12-09 22:35

A kind of activity on an event that can trigger a workflow, selected with `on.<event_name>.types`.

### Sources

| Source | Status | Verification |
|--------|--------|---------------|
| [GitHub Docs](https://docs.github.com/en/actions/reference/workflows-and-actions/workflow-syntax#onevent_nametypes) | VERIFIED | [Verification](github-workflow-triggers-and-params-verification.md#activity-type) |

### Description

The `types` keyword narrows which activity starts a run. For the `issues` event, `opened` and `labeled` are two activity types.

### See Also

### Referenced By

- [FINDING-2026-12-09-1](github-workflow-triggers-and-params-facts.md#finding-2026-12-09-1) - Issues event and activity types

## GITHUB_TOKEN

**Captured:** 2026-12-09 22:35

A secret GitHub creates for each workflow job, used to authenticate as the GitHub Actions app installed on the repository.

### Sources

| Source | Status | Verification |
|--------|--------|---------------|
| [GitHub Docs](https://docs.github.com/en/actions/concepts/security/github_token#about-the-github_token) | VERIFIED | [Verification](github-workflow-triggers-and-params-verification.md#github_token) |

### Description

It is an installation access token limited to the repository containing the workflow, and expires when the job finishes or reaches its maximum lifetime.

### See Also

### Referenced By

- [FINDING-2026-12-09-8](github-workflow-triggers-and-params-facts.md#finding-2026-12-09-8) - GH_TOKEN and GITHUB_TOKEN

## Issue form

**Captured:** 2026-12-09 22:35

A YAML-defined issue template in `.github/ISSUE_TEMPLATE` whose responses become the markdown body of an issue.

### Sources

| Source | Status | Verification |
|--------|--------|---------------|
| [GitHub Docs](https://docs.github.com/en/communities/using-templates-to-encourage-useful-issues-and-pull-requests/syntax-for-issue-forms) | VERIFIED | [Verification](github-workflow-triggers-and-params-verification.md#issue-form) |

### Description

Forms can set default labels and assignees.

### See Also

### Referenced By

- [FINDING-2026-12-09-6](github-workflow-triggers-and-params-facts.md#finding-2026-12-09-6) - Form labels, body and location
