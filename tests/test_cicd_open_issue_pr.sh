#!/usr/bin/env bash
# Tests for .cicd/scripts/open-issue-pr.sh: argument checks, the refusals that push nothing, and the push and pull request.
source "$(dirname "${BASH_SOURCE[0]}")/cicd_test_lib.sh"

NAME=add-targets/issue-123-add-llama-cpp-v0-6-0
on_issue_branch() { git switch -q -c "$NAME"; git commit -q --allow-empty -m work; }
pr() { run "$CS/open-issue-pr.sh" "${1:-123}" "${2:-$BASE}"; }
ready() { on_issue_branch; pr "$@"; }
expect_nothing_pushed() { expect_status 1; ! git -C "$ORIGIN" rev-parse -q --verify "refs/heads/$NAME" || fail pushed; expect_absent "$LOG/pr--head"; }

# Tests that a missing base branch argument is a usage error.
# Expected outcome: exit status 2 with usage on stderr.
# Gherkin:
#   Scenario: open-issue-pr.sh without a base branch is a usage error
#     Given a repository on an issue branch
#     When open-issue-pr.sh 123 runs
#     Then it exits 2 with usage on stderr
test_no_base() { on_issue_branch; run "$CS/open-issue-pr.sh" 123; expect_status 2; expect_stderr Usage; }

# Tests that running with no arguments is a usage error.
# Expected outcome: exit status 2 with usage on stderr.
# Gherkin:
#   Scenario: open-issue-pr.sh without any argument is a usage error
#     Given a repository on an issue branch
#     When open-issue-pr.sh runs with no arguments
#     Then it exits 2 with usage on stderr
test_no_arguments() { on_issue_branch; run "$CS/open-issue-pr.sh"; expect_status 2; expect_stderr Usage; }

# Tests that a non-numeric issue number is rejected as a usage error.
# Expected outcome: exit status 2 with usage on stderr.
# Gherkin:
#   Scenario: open-issue-pr.sh rejects a non-numeric issue number
#     Given a repository on an issue branch
#     When open-issue-pr.sh abc releases/release-1.2.0 runs
#     Then it exits 2 with usage on stderr
test_non_numeric() { ready abc; expect_status 2; expect_stderr Usage; }

# Tests that the script completes with standard input closed, so it never waits for a terminal.
# Expected outcome: exit status 0.
# Gherkin:
#   Scenario: A script completes with no terminal input
#     Given standard input is closed
#     When open-issue-pr.sh 123 releases/release-1.2.0 runs on a ready issue branch
#     Then it exits 0
test_no_terminal() { ready; expect_status 0; }

# Tests that the current branch is pushed to origin at the same commit.
# Expected outcome: origin's branch points at the same commit as HEAD.
# Gherkin:
#   Scenario: The current branch is pushed
#     Given the current branch is an issue branch with one new commit
#     When open-issue-pr.sh 123 releases/release-1.2.0 runs
#     Then origin has that branch at the same commit
test_pushed() { ready; expect_eq "$(git -C "$ORIGIN" rev-parse "$NAME")" "$(git rev-parse HEAD)"; }

# Tests that gh pr create receives the current branch as its head.
# Expected outcome: the --head value passed to gh is the issue branch name.
# Gherkin:
#   Scenario: The pull request head is the current branch
#     Given the current branch is add-targets/issue-123-add-llama-cpp-v0-6-0
#     When open-issue-pr.sh 123 releases/release-1.2.0 runs
#     Then gh pr create receives that branch as head
test_head() { ready; expect_eq "$(cat "$LOG/pr--head")" "$NAME"; }

# Tests that gh pr create receives the given base branch as its base.
# Expected outcome: the --base value passed to gh is releases/release-1.2.0.
# Gherkin:
#   Scenario: The pull request base is the given branch
#     Given an issue branch with one new commit
#     When open-issue-pr.sh 123 releases/release-1.2.0 runs
#     Then gh pr create receives releases/release-1.2.0 as base
test_base() { ready; expect_eq "$(cat "$LOG/pr--base")" "$BASE"; }

# Tests that gh pr create receives the issue title as the pull request title.
# Expected outcome: the --title value passed to gh is "[Add llama.cpp]: v0.6.0".
# Gherkin:
#   Scenario: The pull request takes the issue title
#     Given issue 123 has the title "[Add llama.cpp]: v0.6.0"
#     When open-issue-pr.sh 123 releases/release-1.2.0 runs
#     Then gh pr create receives that title
test_title() { ready; expect_eq "$(cat "$LOG/pr--title")" '[Add llama.cpp]: v0.6.0'; }

# Tests that gh pr create receives a body naming the issue.
# Expected outcome: the --body value passed to gh is "Refs #123".
# Gherkin:
#   Scenario: The pull request body names the issue
#     Given a readable issue 123
#     When open-issue-pr.sh 123 releases/release-1.2.0 runs
#     Then gh pr create receives the body "Refs #123"
test_body() { ready; expect_eq "$(cat "$LOG/pr--body")" 'Refs #123'; }

# Tests that shell syntax in an issue title reaches gh unchanged and is never evaluated.
# Expected outcome: the --title value passed to gh is the literal title text.
# Gherkin:
#   Scenario: Shell characters in a title are not evaluated
#     Given issue 125 has the title "Crash on $(reboot) start"
#     When open-issue-pr.sh 125 releases/release-1.2.0 runs
#     Then gh pr create receives that title unchanged
test_shell_title() { export STUB_ISSUE_TITLE='Crash on $(reboot) start'; ready 125; expect_eq "$(cat "$LOG/pr--title")" 'Crash on $(reboot) start'; }

# Tests that the pull request URL printed by gh is the last line of standard output.
# Expected outcome: the last line of stdout is the URL from the stub.
# Gherkin:
#   Scenario: The pull request URL is the last line of stdout
#     Given gh pr create prints a pull request URL
#     When open-issue-pr.sh 123 releases/release-1.2.0 succeeds
#     Then the last line of stdout is that URL
test_prints_url() { ready; expect_eq "$(tail -n1 "$LOG/out")" "$STUB_PR_URL"; }

# Tests that a detached HEAD stops the script before anything is pushed.
# Expected outcome: exit status 1 and nothing pushed.
# Gherkin:
#   Scenario: A detached HEAD stops the script
#     Given no branch is checked out
#     When open-issue-pr.sh 123 releases/release-1.2.0 runs
#     Then it exits 1 and nothing is pushed
test_detached() { on_issue_branch; git switch -q --detach; pr; expect_nothing_pushed; }

# Tests that running on the base branch stops the script and leaves origin's base branch unchanged.
# Expected outcome: exit status 1 and origin's base branch is unchanged.
# Gherkin:
#   Scenario: Running on the base branch stops the script
#     Given the current branch is releases/release-1.2.0
#     When open-issue-pr.sh 123 releases/release-1.2.0 runs
#     Then it exits 1 and nothing is pushed
test_on_base() { git commit -q --allow-empty -m work; local c; c="$(git -C "$ORIGIN" rev-parse "$BASE")"; pr; expect_status 1; expect_eq "$(git -C "$ORIGIN" rev-parse "$BASE")" "$c"; }

# Tests that a branch with no commits beyond the base on origin stops the script.
# Expected outcome: exit status 1 and nothing pushed.
# Gherkin:
#   Scenario: A branch with no new commits stops the script
#     Given the current branch has no commits beyond origin's releases/release-1.2.0
#     When open-issue-pr.sh 123 releases/release-1.2.0 runs
#     Then it exits 1 and nothing is pushed
test_no_commits() { git switch -q -c "$NAME"; pr; expect_nothing_pushed; }

# Tests that a base branch missing from origin stops the script before anything is pushed.
# Expected outcome: exit status 1 and nothing pushed.
# Gherkin:
#   Scenario: A missing base branch stops the pull request script
#     Given origin has no branch releases/release-9.9.9
#     When open-issue-pr.sh 123 releases/release-9.9.9 runs
#     Then it exits 1 and nothing is pushed
test_missing_base() { ready 123 releases/release-9.9.9; expect_nothing_pushed; }

# Tests that an issue which gh cannot read stops the script before anything is pushed.
# Expected outcome: exit status 1 and nothing pushed.
# Gherkin:
#   Scenario: An unreadable issue stops the pull request script
#     Given gh issue view fails for issue 999
#     When open-issue-pr.sh 999 releases/release-1.2.0 runs
#     Then it exits 1 and nothing is pushed
test_unreadable_issue() { export STUB_GH_ISSUE_FAIL=1; ready 999; expect_nothing_pushed; }

# Tests that a rejected push stops the script and gh pr create is never called.
# Expected outcome: exit status 1, nothing pushed, and no gh pr create call recorded.
# Gherkin:
#   Scenario: A failed push opens no pull request
#     Given origin rejects the push
#     When open-issue-pr.sh 123 releases/release-1.2.0 runs
#     Then it exits 1 and gh pr create is not called
test_failed_push() { printf '#!/bin/sh\nexit 1\n' > "$ORIGIN/hooks/pre-receive"; chmod +x "$ORIGIN/hooks/pre-receive"; ready; expect_nothing_pushed; }

# Tests that a failed gh pr create is reported as a failure.
# Expected outcome: exit status 1.
# Gherkin:
#   Scenario: A failed pull request creation is reported
#     Given gh pr create fails
#     When open-issue-pr.sh 123 releases/release-1.2.0 runs
#     Then it exits 1
test_failed_creation() { export STUB_GH_PR_FAIL=1; ready; expect_status 1; }

# Tests that a branch pushed before a failed gh pr create stays on origin.
# Expected outcome: origin still has the issue branch.
# Gherkin:
#   Scenario: A pushed branch stays pushed
#     Given gh pr create fails after the push
#     When open-issue-pr.sh 123 releases/release-1.2.0 runs
#     Then origin still has the branch
test_stays_pushed() { export STUB_GH_PR_FAIL=1; ready; git -C "$ORIGIN" rev-parse -q --verify "refs/heads/$NAME" > /dev/null || fail gone; }

# Tests that the pull request script acts on the repository holding it when run by its full path from another repository.
# Expected outcome: the issue branch of the script's repository is pushed, and the command exits 0.
# Gherkin:
#   Scenario: open-issue-pr.sh acts on its own repository
#     Given the current directory is a different git repository
#     When open-issue-pr.sh 123 releases/release-1.2.0 runs by its full path
#     Then the issue branch of the repository holding the script is pushed
test_acts_on_own_repo() {
    on_issue_branch
    git init -q -b main "$FIXTURE/other"; cd "$FIXTURE/other" || fail cd
    pr; expect_status 0
    expect_eq "$(git -C "$ORIGIN" rev-parse "$NAME")" "$(git -C "$REPO" rev-parse HEAD)"
}

# Tests that open-issue-pr.sh disables git's terminal prompts for every remote command.
# Expected outcome: exit status 0, and every fetch, push or ls-remote recorded by the git stub had GIT_TERMINAL_PROMPT=0.
# Gherkin:
#   Scenario: open-issue-pr.sh disables git prompts
#     Given a ready fixture
#     When open-issue-pr.sh runs successfully
#     Then every git command that contacts a remote receives GIT_TERMINAL_PROMPT=0
test_prompts_disabled() { ready; expect_status 0; expect_prompts_disabled; }

# Tests that a failed commit count stops open-issue-pr.sh with exit status 1 and nothing is pushed.
# Expected outcome: exit status 1, origin has no issue branch, and gh pr create is not called.
# Gherkin:
#   Scenario: A failed commit count exits 1
#     Given git rev-list fails
#     When open-issue-pr.sh 123 releases/release-1.2.0 runs
#     Then it exits 1 and nothing is pushed
test_failed_commit_count() { export STUB_GIT_FAIL=rev-list; ready; expect_nothing_pushed; }

# Tests that a base branch which cannot be fetched is reported as a fetch failure on stderr.
# Expected outcome: stderr says the base branch could not be fetched from origin.
# Gherkin:
#   Scenario: The pull request script reports a failed fetch
#     Given origin cannot be reached
#     When open-issue-pr.sh 123 releases/release-1.2.0 runs
#     Then stderr says the base branch could not be fetched from origin
test_reports_failed_fetch() { export STUB_GIT_FAIL=fetch; ready; expect_stderr 'could not be fetched from origin'; }

# Tests that open-issue-pr.sh works when called by a relative path with CDPATH set.
# Expected outcome: exit status 0.
# Gherkin:
#   Scenario: open-issue-pr.sh runs with CDPATH set
#     Given CDPATH is exported
#     When open-issue-pr.sh 123 releases/release-1.2.0 runs by a relative path
#     Then it exits 0
test_cdpath() { on_issue_branch; export CDPATH="$FIXTURE"; cd "$FIXTURE" || fail cd; run repo/.cicd/scripts/open-issue-pr.sh 123 "$BASE"; expect_status 0; }

# Tests that running on main stops open-issue-pr.sh and leaves origin's main unchanged.
# Expected outcome: exit status 1 and origin's main is the same commit as before the run.
# Gherkin:
#   Scenario: Running on main stops the script
#     Given the current branch is main with a commit beyond origin's releases/release-1.2.0
#     When open-issue-pr.sh 123 releases/release-1.2.0 runs
#     Then it exits 1 and origin's main is unchanged
test_refuses_main() {
    git push -q origin "HEAD:refs/heads/main"
    local before; before="$(git -C "$ORIGIN" rev-parse refs/heads/main)"
    git switch -q -c main; git commit -q --allow-empty -m work
    pr; expect_status 1
    expect_eq "$(git -C "$ORIGIN" rev-parse refs/heads/main)" "$before"
}

# Tests that an issue branch tracking origin's main, with push.default set to upstream, is pushed to its own name and leaves main alone.
# Expected outcome: exit status 0, origin's main unchanged, and origin holds the issue branch at HEAD.
# Gherkin:
#   Scenario: A branch that tracks main is pushed to its own name
#     Given an issue branch that tracks origin's main and push.default is upstream
#     When open-issue-pr.sh 123 releases/release-1.2.0 runs
#     Then origin's main is unchanged
test_tracks_main() {
    git push -q origin "HEAD:refs/heads/main"
    local before; before="$(git -C "$ORIGIN" rev-parse refs/heads/main)"
    on_issue_branch
    git branch -q --set-upstream-to=origin/main "$NAME"; git config push.default upstream
    pr; expect_status 0
    expect_eq "$(git -C "$ORIGIN" rev-parse refs/heads/main)" "$before"
    expect_eq "$(git -C "$ORIGIN" rev-parse "$NAME")" "$(git rev-parse HEAD)"
}

# Tests that a remote.origin.push mapping of the issue branch to main cannot redirect the push to main.
# Expected outcome: exit status 0, origin's main unchanged, and origin holds the issue branch at HEAD.
# Gherkin:
#   Scenario: A push mapping cannot redirect the push to main
#     Given remote.origin.push maps the issue branch to main
#     When open-issue-pr.sh 123 releases/release-1.2.0 runs
#     Then origin's main is unchanged
test_push_mapping() {
    git push -q origin "HEAD:refs/heads/main"
    local before; before="$(git -C "$ORIGIN" rev-parse refs/heads/main)"
    git config remote.origin.push "refs/heads/$NAME:refs/heads/main"
    on_issue_branch
    pr; expect_status 0
    expect_eq "$(git -C "$ORIGIN" rev-parse refs/heads/main)" "$before"
    expect_eq "$(git -C "$ORIGIN" rev-parse "$NAME")" "$(git rev-parse HEAD)"
}

# Tests that open-issue-pr.sh rejects a pull request number before pushing anything.
# Expected outcome: exit status 1, nothing pushed, and no gh pr create call.
# Gherkin:
#   Scenario: The pull request script rejects a pull request number
#     Given number 46 is a pull request
#     When open-issue-pr.sh 46 releases/release-1.2.0 runs
#     Then it exits 1 and nothing is pushed
test_rejects_pull_request() { export STUB_ISSUE_KIND=pull; ready 46; expect_nothing_pushed; }

run_tests "$@"
