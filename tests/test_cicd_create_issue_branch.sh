#!/usr/bin/env bash
# Tests for .cicd/scripts/create-issue-branch.sh: argument checks, branch naming, and the refusals that create no branch.
source "$(dirname "${BASH_SOURCE[0]}")/cicd_test_lib.sh"

NAME=add-targets/issue-123-add-llama-cpp-v0-6-0
branch() { run "$CS/create-issue-branch.sh" "${1:-123}" "${2:-$BASE}"; }
current() { git -C "$REPO" branch --show-current; }
expect_no_branch() { expect_status 1; expect_eq "$(current)" "$BASE"; expect_eq "$(git -C "$REPO" branch --list | wc -l)" 1; }

# Tests that a missing base branch argument is a usage error.
# Expected outcome: exit status 2 with usage on stderr.
# Gherkin:
#   Scenario: create-issue-branch.sh without a base branch is a usage error
#     Given a repository on branch main
#     When create-issue-branch.sh 123 runs
#     Then it exits 2 with usage on stderr
test_no_base() { run "$CS/create-issue-branch.sh" 123; expect_status 2; expect_stderr Usage; }

# Tests that running with no arguments is a usage error.
# Expected outcome: exit status 2 with usage on stderr.
# Gherkin:
#   Scenario: create-issue-branch.sh without any argument is a usage error
#     Given a repository on branch main
#     When create-issue-branch.sh runs with no arguments
#     Then it exits 2 with usage on stderr
test_no_arguments() { run "$CS/create-issue-branch.sh"; expect_status 2; expect_stderr Usage; }

# Tests that a non-numeric issue number is a usage error.
# Expected outcome: exit status 2 with usage on stderr.
# Gherkin:
#   Scenario: A non-numeric issue number is a usage error
#     Given a repository on branch main
#     When create-issue-branch.sh "12;ls" releases/release-1.2.0 runs
#     Then it exits 2 with usage on stderr
test_non_numeric() { branch '12;ls'; expect_status 2; expect_stderr Usage; }

# Tests that a third argument is a usage error.
# Expected outcome: exit status 2 with usage on stderr.
# Gherkin:
#   Scenario: An extra argument is a usage error
#     Given a repository on branch main
#     When create-issue-branch.sh 123 releases/release-1.2.0 extra runs
#     Then it exits 2 with usage on stderr
test_extra_argument() { run "$CS/create-issue-branch.sh" 123 "$BASE" extra; expect_status 2; expect_stderr Usage; }

# Tests that an add-support issue gets a branch named from its label and title.
# Expected outcome: the current branch is add-targets/issue-123-add-llama-cpp-v0-6-0.
# Gherkin:
#   Scenario: An add-support issue gets its branch
#     Given issue 123 has the label add-targets and the title "[Add llama.cpp]: v0.6.0"
#     And origin has the branch releases/release-1.2.0
#     When create-issue-branch.sh 123 releases/release-1.2.0 runs
#     Then the current branch is add-targets/issue-123-add-llama-cpp-v0-6-0
test_add_support_branch() { branch; expect_status 0; expect_eq "$(current)" "$NAME"; }

# Tests that the new branch starts at the base branch as origin has it, not as the local copy has it.
# Expected outcome: HEAD equals origin's releases/release-1.2.0.
# Gherkin:
#   Scenario: The new branch starts at the base branch on origin
#     Given the local releases/release-1.2.0 is one commit behind origin
#     When create-issue-branch.sh 123 releases/release-1.2.0 runs
#     Then the new branch points at the commit origin has for releases/release-1.2.0
test_starts_at_origin_base() {
    git commit -q --allow-empty -m ahead; git push -q origin "$BASE"; git reset -q --hard HEAD~1
    branch; expect_status 0
    expect_eq "$(git rev-parse HEAD)" "$(git -C "$ORIGIN" rev-parse "$BASE")"
}

# Tests that the branch script creates no commit.
# Expected outcome: HEAD is unchanged after a successful run.
# Gherkin:
#   Scenario: The branch script does not commit
#     Given origin's releases/release-1.2.0 is at commit C
#     When create-issue-branch.sh 123 releases/release-1.2.0 succeeds
#     Then the new branch points at C
test_no_commit() { local c; c="$(git rev-parse HEAD)"; branch; expect_status 0; expect_eq "$(git rev-parse HEAD)" "$c"; }

# Tests that the branch script pushes nothing.
# Expected outcome: origin holds only the base branch after a successful run.
# Gherkin:
#   Scenario: The branch script does not push
#     Given a valid add-support issue 123
#     When create-issue-branch.sh 123 releases/release-1.2.0 succeeds
#     Then origin has no new branch
test_no_push() { branch; expect_status 0; expect_eq "$(git -C "$ORIGIN" for-each-ref --format='%(refname:short)')" "$BASE"; }

# Tests that the branch name is the last line of standard output.
# Expected outcome: the last line of stdout is add-targets/issue-123-add-llama-cpp-v0-6-0.
# Gherkin:
#   Scenario: The branch name is the last line of stdout
#     Given issue 123 has the label add-targets and the title "[Add llama.cpp]: v0.6.0"
#     When create-issue-branch.sh 123 releases/release-1.2.0 succeeds
#     Then the last line of stdout is add-targets/issue-123-add-llama-cpp-v0-6-0
test_prints_name() { branch; expect_eq "$(tail -n1 "$LOG/out")" "$NAME"; }

# Tests that a title longer than five words is cut to its first five words.
# Expected outcome: the current branch is bug/issue-124-container-toolkit-is-not-detected.
# Gherkin:
#   Scenario: A long title is cut to five words
#     Given issue 124 has the label bug and the title "Container toolkit is not detected on rootless hosts"
#     When create-issue-branch.sh 124 releases/release-1.2.0 runs
#     Then the current branch is bug/issue-124-container-toolkit-is-not-detected
test_long_title() {
    export STUB_ISSUE_LABELS=bug STUB_ISSUE_TITLE='Container toolkit is not detected on rootless hosts'
    branch 124; expect_eq "$(current)" bug/issue-124-container-toolkit-is-not-detected
}

# Tests that shell syntax in a title is reduced to plain words in the branch name.
# Expected outcome: the current branch is bug/issue-125-crash-on-reboot-start.
# Gherkin:
#   Scenario: Shell characters in a title do not reach the branch name
#     Given issue 125 has the label bug and the title "Crash on $(reboot) start"
#     When create-issue-branch.sh 125 releases/release-1.2.0 runs
#     Then the current branch is bug/issue-125-crash-on-reboot-start
test_shell_characters() {
    export STUB_ISSUE_LABELS=bug STUB_ISSUE_TITLE='Crash on $(reboot) start'
    branch 125; expect_eq "$(current)" bug/issue-125-crash-on-reboot-start
}

# Tests that a label outside the four accepted labels does not change the branch prefix.
# Expected outcome: the branch name starts with add-targets/.
# Gherkin:
#   Scenario: A label outside the four is ignored
#     Given issue 123 has the labels add-targets and llama-cpp
#     When create-issue-branch.sh 123 releases/release-1.2.0 runs
#     Then the branch name starts with add-targets/
test_other_label_ignored() { export STUB_ISSUE_LABELS='add-targets llama-cpp'; branch; expect_eq "$(current)" "$NAME"; }

# Tests that a bug issue gets a branch with the bug prefix.
# Expected outcome: the branch name starts with bug/.
# Gherkin:
#   Scenario: A bug issue gets a bug branch
#     Given issue 123 has the label bug
#     When create-issue-branch.sh 123 releases/release-1.2.0 runs
#     Then the branch name starts with bug/
test_bug_branch() { export STUB_ISSUE_LABELS=bug; branch; [[ "$(current)" == bug/* ]] || fail "$(current)"; }

# Tests that an enhancement issue gets a branch with the enhancement prefix.
# Expected outcome: the branch name starts with enhancement/.
# Gherkin:
#   Scenario: An enhancement issue gets an enhancement branch
#     Given issue 123 has the label enhancement
#     When create-issue-branch.sh 123 releases/release-1.2.0 runs
#     Then the branch name starts with enhancement/
test_enhancement_branch() { export STUB_ISSUE_LABELS=enhancement; branch; [[ "$(current)" == enhancement/* ]] || fail "$(current)"; }

# Tests that an infrastructure issue gets a branch with the infrastructure prefix.
# Expected outcome: the branch name starts with infrastructure/.
# Gherkin:
#   Scenario: An infrastructure issue gets an infrastructure branch
#     Given issue 123 has the label infrastructure
#     When create-issue-branch.sh 123 releases/release-1.2.0 runs
#     Then the branch name starts with infrastructure/
test_infrastructure_branch() { export STUB_ISSUE_LABELS=infrastructure; branch; [[ "$(current)" == infrastructure/* ]] || fail "$(current)"; }

# Tests that a title word with no usable characters is dropped from the branch name.
# Expected outcome: the current branch is bug/issue-126-build-fails-on-arm.
# Gherkin:
#   Scenario: A word with no usable characters is dropped
#     Given issue 126 has the label bug and the title "Build fails - on arm"
#     When create-issue-branch.sh 126 releases/release-1.2.0 runs
#     Then the current branch is bug/issue-126-build-fails-on-arm
test_dropped_word() {
    export STUB_ISSUE_LABELS=bug STUB_ISSUE_TITLE='Build fails - on arm'
    branch 126; expect_eq "$(current)" bug/issue-126-build-fails-on-arm
}

# Tests that an issue which gh cannot read stops the script before any branch exists.
# Expected outcome: exit status 1, and no new branch is created.
# Gherkin:
#   Scenario: An issue that cannot be read stops the script
#     Given gh issue view fails for issue 999
#     When create-issue-branch.sh 999 releases/release-1.2.0 runs
#     Then it exits 1 and no branch is created
test_unreadable_issue() { export STUB_GH_ISSUE_FAIL=1; branch 999; expect_no_branch; }

# Tests that an issue with no labels stops the script.
# Expected outcome: exit status 1, and no new branch is created.
# Gherkin:
#   Scenario: An issue with none of the four labels stops the script
#     Given issue 123 has no labels
#     When create-issue-branch.sh 123 releases/release-1.2.0 runs
#     Then it exits 1 and no branch is created
test_no_label() { export STUB_ISSUE_LABELS=''; branch; expect_no_branch; }

# Tests that an issue with two accepted labels stops the script.
# Expected outcome: exit status 1, and no new branch is created.
# Gherkin:
#   Scenario: An issue with two of the four labels stops the script
#     Given issue 123 has the labels bug and add-targets
#     When create-issue-branch.sh 123 releases/release-1.2.0 runs
#     Then it exits 1 and no branch is created
test_two_of_four_labels() { export STUB_ISSUE_LABELS='bug add-targets'; branch; expect_no_branch; }

# Tests that a title with fewer than three usable words stops the script.
# Expected outcome: exit status 1, and no new branch is created.
# Gherkin:
#   Scenario: A title with fewer than three words stops the script
#     Given issue 123 has the label bug and the title "It crashes"
#     When create-issue-branch.sh 123 releases/release-1.2.0 runs
#     Then it exits 1 and no branch is created
test_short_title() { export STUB_ISSUE_LABELS=bug STUB_ISSUE_TITLE='It crashes'; branch; expect_no_branch; }

# Tests that a base branch absent from origin stops the script.
# Expected outcome: exit status 1, and no new branch is created.
# Gherkin:
#   Scenario: A base branch missing from origin stops the script
#     Given origin has no branch releases/release-9.9.9
#     When create-issue-branch.sh 123 releases/release-9.9.9 runs
#     Then it exits 1 and no branch is created
test_missing_base() { branch 123 releases/release-9.9.9; expect_no_branch; }

# Tests that a branch name already in use locally stops the script.
# Expected outcome: exit status 1, and the current branch is unchanged.
# Gherkin:
#   Scenario: A branch that exists locally stops the script
#     Given a local branch add-targets/issue-123-add-llama-cpp-v0-6-0 exists
#     When create-issue-branch.sh 123 releases/release-1.2.0 runs for that issue
#     Then it exits 1 and the current branch is unchanged
test_exists_locally() { git branch "$NAME"; branch; expect_status 1; expect_eq "$(current)" "$BASE"; }

# Tests that a branch name already on origin stops the script.
# Expected outcome: exit status 1, and the current branch is unchanged.
# Gherkin:
#   Scenario: A branch that exists on origin stops the script
#     Given origin has the branch add-targets/issue-123-add-llama-cpp-v0-6-0
#     When create-issue-branch.sh 123 releases/release-1.2.0 runs for that issue
#     Then it exits 1 and the current branch is unchanged
test_exists_on_origin() { git push -q origin "HEAD:refs/heads/$NAME"; branch; expect_status 1; expect_eq "$(current)" "$BASE"; }

# Tests that the branch script acts on the repository holding it when run by its full path from another repository.
# Expected outcome: the branch is created in the script's repository and the other repository is unchanged.
# Gherkin:
#   Scenario: create-issue-branch.sh acts on its own repository
#     Given the current directory is a different git repository
#     When create-issue-branch.sh 123 releases/release-1.2.0 runs by its full path
#     Then the branch is created in the repository holding the script and the other repository is unchanged
test_acts_on_own_repo() {
    git init -q -b main "$FIXTURE/other"; git -C "$FIXTURE/other" commit -q --allow-empty -m other
    cd "$FIXTURE/other" || fail cd
    branch; expect_status 0
    expect_eq "$(git -C "$REPO" branch --show-current)" "$NAME"
    expect_eq "$(git -C "$FIXTURE/other" branch --show-current)" main
    expect_eq "$(git -C "$FIXTURE/other" branch --list | wc -l)" 1
}

# Tests that a failed origin query stops the branch script before any branch is created.
# Expected outcome: exit status 1 and no new branch.
# Gherkin:
#   Scenario: A failed origin query stops the branch script
#     Given git ls-remote against origin fails with a status other than "not found"
#     When create-issue-branch.sh 123 releases/release-1.2.0 runs
#     Then it exits 1 and no branch is created
test_origin_query_fails() { export STUB_ORIGIN_QUERY_FAIL=1; branch; expect_no_branch; }

# Tests that create-issue-branch.sh disables git's terminal prompts for every remote command.
# Expected outcome: exit status 0, and every fetch or ls-remote recorded by the git stub had GIT_TERMINAL_PROMPT=0.
# Gherkin:
#   Scenario: create-issue-branch.sh disables git prompts
#     Given a ready fixture
#     When create-issue-branch.sh runs successfully
#     Then every git command that contacts a remote receives GIT_TERMINAL_PROMPT=0
test_prompts_disabled() { branch; expect_status 0; expect_prompts_disabled; }

# Tests that a failed git switch stops create-issue-branch.sh with exit status 1, not with git's own status.
# Expected outcome: exit status 1.
# Gherkin:
#   Scenario: A failed branch switch exits 1
#     Given git switch fails
#     When create-issue-branch.sh 123 releases/release-1.2.0 runs
#     Then it exits 1
test_failed_switch() { export STUB_GIT_FAIL=switch; branch; expect_status 1; }

# Tests that a base branch which cannot be fetched is reported as a fetch failure on stderr.
# Expected outcome: stderr says the base branch could not be fetched from origin.
# Gherkin:
#   Scenario: The branch script reports a failed fetch
#     Given origin cannot be reached
#     When create-issue-branch.sh 123 releases/release-1.2.0 runs
#     Then stderr says the base branch could not be fetched from origin
test_reports_failed_fetch() { export STUB_GIT_FAIL=fetch; branch; expect_stderr 'could not be fetched from origin'; }

# Tests that create-issue-branch.sh works when called by a relative path with CDPATH set.
# Expected outcome: exit status 0.
# Gherkin:
#   Scenario: create-issue-branch.sh runs with CDPATH set
#     Given CDPATH is exported
#     When create-issue-branch.sh 123 releases/release-1.2.0 runs by a relative path
#     Then it exits 0
test_cdpath() { export CDPATH="$FIXTURE"; cd "$FIXTURE" || fail cd; run repo/.cicd/scripts/create-issue-branch.sh 123 "$BASE"; expect_status 0; }

# Tests that create-issue-branch.sh rejects a pull request number before creating a branch.
# Expected outcome: exit status 1 and no new branch.
# Gherkin:
#   Scenario: The branch script rejects a pull request number
#     Given number 46 is a pull request with the label bug
#     When create-issue-branch.sh 46 releases/release-1.2.0 runs
#     Then it exits 1 and no branch is created
test_rejects_pull_request() { export STUB_ISSUE_KIND=pull STUB_ISSUE_LABELS=bug; branch 46; expect_no_branch; }

run_tests "$@"
