# GitHub Workflow Triggers and Parameters - Index

## Knowledge Summary

**Overview:** How GitHub Actions workflows are triggered by issues and labels, receive issue data, and authenticate `gh`, for issues #52 and #31.

**Research Domains:** Triggers, labels, issue forms, parameters, credentials, release branches

**Core Terminology:** Activity type, GITHUB_TOKEN, Issue form

**Verification Status:**
- Verified: 13 findings
- Unverified: 0 findings
- Disproven: 0 findings
- **Status:** completed

**Total Findings:** 13

**Last Updated:** 2026-12-09

---

**Topic:** github-workflow-triggers-and-params

## Fact Files

- `github-workflow-triggers-and-params-facts.md` - Findings with citations
  - Companion disproven: `github-workflow-triggers-and-params-disproven.md` (pending)

## Findings

| Finding | Topic | Name | Terms |
|---------|-------|------|-------|
| [FINDING-2026-12-09-8](github-workflow-triggers-and-params-facts.md#finding-2026-12-09-8) | Credentials | GH_TOKEN and GITHUB_TOKEN | |
| [FINDING-2026-12-09-13](github-workflow-triggers-and-params-facts.md#finding-2026-12-09-13) | Credentials | Git push from checkout | |
| [FINDING-2026-12-09-10](github-workflow-triggers-and-params-facts.md#finding-2026-12-09-10) | Credentials | GITHUB_TOKEN events and further workflows | |
| [FINDING-2026-12-09-9](github-workflow-triggers-and-params-facts.md#finding-2026-12-09-9) | Credentials | Permissions and repository setting | |
| [FINDING-2026-12-09-6](github-workflow-triggers-and-params-facts.md#finding-2026-12-09-6) | Issue forms | Form labels, body and location | |
| [FINDING-2026-12-09-3](github-workflow-triggers-and-params-facts.md#finding-2026-12-09-3) | Labels | Filtering by label with conditionals | |
| [FINDING-2026-12-09-4](github-workflow-triggers-and-params-facts.md#finding-2026-12-09-4) | Labels | Multiple matching workflows all run | |
| [FINDING-2026-12-09-5](github-workflow-triggers-and-params-facts.md#finding-2026-12-09-5) | Labels | opened and labeled both fire | |
| [FINDING-2026-12-09-7](github-workflow-triggers-and-params-facts.md#finding-2026-12-09-7) | Parameters | Passing issue data safely | |
| [FINDING-2026-12-09-11](github-workflow-triggers-and-params-facts.md#finding-2026-12-09-11) | Release branch | Checkout and PR base default to the default branch | |
| [FINDING-2026-12-09-12](github-workflow-triggers-and-params-facts.md#finding-2026-12-09-12) | Release branch | Issue auto-close needs the default branch | |
| [FINDING-2026-12-09-2](github-workflow-triggers-and-params-facts.md#finding-2026-12-09-2) | Triggers | Issue workflows run from the default branch | |
| [FINDING-2026-12-09-1](github-workflow-triggers-and-params-facts.md#finding-2026-12-09-1) | Triggers | Issues event and activity types | |
