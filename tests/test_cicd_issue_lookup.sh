#!/usr/bin/env bash
# Isolated tests for .cicd/scripts/issue-lookup.sh: require_issue_number called directly, for an issue, a pull request and a gh failure.
source "$(dirname "${BASH_SOURCE[0]}")/cicd_test_lib.sh"

# Runs require_issue_number in a fresh bash, with the fixture's stubbed PATH, for the given number.
call_require() { run bash -c 'source "$1/script-args.sh"; source "$1/issue-lookup.sh"; require_issue_number "$2"' _ "$CS" "$1"; }

# Tests that require_issue_number accepts a number whose gh URL is an issue URL.
# Expected outcome: exit status 0. No spec scenario names the accepting branch; this is the isolated unit of the rejection scenarios below.
# Gherkin:
#   Scenario: The branch script rejects a pull request number
#     Given number 46 is a pull request with the label bug
#     When create-issue-branch.sh 46 releases/release-1.2.0 runs
#     Then it exits 1 and no branch is created
test_accepts_issue() { call_require 46; expect_status 0; }

# Tests that require_issue_number rejects a number whose gh URL is a pull request URL, and says so.
# Expected outcome: exit status 1 and stderr says the number is a pull request.
# Gherkin:
#   Scenario: The branch script rejects a pull request number
#     Given number 46 is a pull request with the label bug
#     When create-issue-branch.sh 46 releases/release-1.2.0 runs
#     Then it exits 1 and no branch is created
test_rejects_pull_request() { export STUB_ISSUE_KIND=pull; call_require 46; expect_status 1; expect_stderr 'is a pull request'; }

# Tests that require_issue_number stops with a could-not-be-read message when gh fails.
# Expected outcome: exit status 1 and stderr says the number could not be read.
# Gherkin:
#   Scenario: The version script stops when the number cannot be read
#     Given gh issue view fails for number 999
#     When add-llamacpp-version.sh v0.6.0 999 runs
#     Then it exits 1 and no file is written
test_gh_failure() { export STUB_GH_ISSUE_FAIL=1; call_require 999; expect_status 1; expect_stderr 'could not be read'; }

# Tests that require_issue_number accepts only an issues URL, so any other URL stops it with the could-not-be-read message.
# Expected outcome: exit status 1 and stderr says the number could not be read.
# Gherkin:
#   Scenario: The version script stops when the number cannot be read
#     Given gh issue view fails for number 999
#     When add-llamacpp-version.sh v0.6.0 999 runs
#     Then it exits 1 and no file is written
test_unexpected_url() { export STUB_ISSUE_KIND=other; call_require 46; expect_status 1; expect_stderr 'could not be read'; }

run_tests "$@"
