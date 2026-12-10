#!/usr/bin/env bash
# Tests for .cicd/scripts/script-args.sh: usage errors, failed checks and issue number validation.
source "$(dirname "${BASH_SOURCE[0]}")/cicd_test_lib.sh"

# Tests that usage_error writes its message and the usage line to stderr and exits 2.
# Expected outcome: exit status 2 with both texts on stderr.
# Gherkin:
#   Scenario: Usage errors exit 2 and show the usage
#     Given the message "bad" and the usage "tool <n>"
#     When usage_error runs
#     Then it exits 2 with both on stderr
test_usage_error() {
    run bash -c 'source "$1/script-args.sh"; usage_error bad "tool <n>"' _ "$CS"
    expect_status 2; expect_stderr bad; expect_stderr 'tool <n>'
}

# Tests that check_failed writes its message to stderr and exits 1.
# Expected outcome: exit status 1 with the message on stderr.
# Gherkin:
#   Scenario: A failed check exits 1
#     Given the message "no such thing"
#     When check_failed runs
#     Then it exits 1 with the message on stderr
test_check_failed() {
    run bash -c 'source "$1/script-args.sh"; check_failed "no such thing"' _ "$CS"
    expect_status 1; expect_stderr 'no such thing'
}

# Tests that is_issue_number accepts a string of digits.
# Expected outcome: is_issue_number succeeds for "123".
# Gherkin:
#   Scenario: Digits are an issue number
#     Given the string "123"
#     When is_issue_number checks it
#     Then it succeeds
test_digits_are_an_issue_number() { source "$CS/script-args.sh" || exit 1; is_issue_number 123 || fail rejected; }

# Tests that is_issue_number rejects text containing shell metacharacters.
# Expected outcome: is_issue_number fails for "12;ls".
# Gherkin:
#   Scenario: Other text is not an issue number
#     Given the string "12;ls"
#     When is_issue_number checks it
#     Then it fails
test_text_is_not_an_issue_number() { source "$CS/script-args.sh" || exit 1; ! is_issue_number '12;ls' || fail accepted; }

# Tests that is_issue_number rejects an empty string.
# Expected outcome: is_issue_number fails for "".
# Gherkin:
#   Scenario: An empty string is not an issue number
#     Given an empty string
#     When is_issue_number checks it
#     Then it fails
test_empty_is_not_an_issue_number() { source "$CS/script-args.sh" || exit 1; ! is_issue_number '' || fail accepted; }

run_tests "$@"
