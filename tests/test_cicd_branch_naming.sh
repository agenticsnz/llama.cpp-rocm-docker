#!/usr/bin/env bash
# Tests for .cicd/scripts/branch-naming.sh: label selection and kebab-case branch name parts.
source "$(dirname "${BASH_SOURCE[0]}")/cicd_test_lib.sh"

# Tests that select_branch_label prints the one accepted label among the labels given.
# Expected outcome: the output is add-targets.
# Gherkin:
#   Scenario: The one accepted label is selected
#     Given the labels llama-cpp and add-targets
#     When select_branch_label reads them
#     Then it prints add-targets
test_one_label_is_selected() { source "$CS/branch-naming.sh" || exit 1; expect_eq "$(printf 'llama-cpp\nadd-targets\n' | select_branch_label)" add-targets; }

# Tests that select_branch_label fails when no labels are given.
# Expected outcome: the function returns a failure status.
# Gherkin:
#   Scenario: No labels selects nothing
#     Given no labels
#     When select_branch_label reads them
#     Then it fails
test_no_labels() { source "$CS/branch-naming.sh" || exit 1; ! select_branch_label < /dev/null || fail accepted; }

# Tests that select_branch_label fails when two accepted labels are given.
# Expected outcome: the function returns a failure status because the choice is ambiguous.
# Gherkin:
#   Scenario: Two accepted labels select nothing
#     Given the labels bug and add-targets
#     When select_branch_label reads them
#     Then it fails
test_two_labels() { source "$CS/branch-naming.sh" || exit 1; ! printf 'bug\nadd-targets\n' | select_branch_label || fail accepted; }

# Tests that kebab_word converts a word with punctuation into kebab case.
# Expected outcome: the output is llama-cpp.
# Gherkin:
#   Scenario: A word becomes kebab case
#     Given the word "[llama.cpp]:"
#     When kebab_word converts it
#     Then it prints llama-cpp
test_kebab_word() { source "$CS/branch-naming.sh" || exit 1; expect_eq "$(kebab_word '[llama.cpp]:')" llama-cpp; }

# Tests that describe_issue_title turns a three-word title into kebab case.
# Expected outcome: the output is add-llama-cpp-v0-6-0.
# Gherkin:
#   Scenario: A three-word title is described
#     Given the title "[Add llama.cpp]: v0.6.0"
#     When describe_issue_title converts it
#     Then it prints add-llama-cpp-v0-6-0
test_three_words() { source "$CS/branch-naming.sh" || exit 1; expect_eq "$(describe_issue_title '[Add llama.cpp]: v0.6.0')" add-llama-cpp-v0-6-0; }

# Tests that describe_issue_title rejects an empty title.
# Expected outcome: the function returns a failure status.
# Gherkin:
#   Scenario: A title with no words is rejected
#     Given an empty title
#     When describe_issue_title converts it
#     Then it fails
test_no_words() { source "$CS/branch-naming.sh" || exit 1; ! describe_issue_title '' || fail accepted; }

# Tests that describe_issue_title rejects a title of a single word.
# Expected outcome: the function returns a failure status because fewer than three words remain.
# Gherkin:
#   Scenario: A one-word title is rejected
#     Given the title "Crash"
#     When describe_issue_title converts it
#     Then it fails
test_one_word() { source "$CS/branch-naming.sh" || exit 1; ! describe_issue_title Crash || fail accepted; }

# Tests that describe_issue_title removes non-ASCII characters from the words it builds.
# Expected outcome: the output is caf-build-fails-badly.
# Gherkin:
#   Scenario: Non-ASCII characters are removed
#     Given the title "Café build fails — badly"
#     When describe_issue_title converts it
#     Then it prints caf-build-fails-badly
test_non_ascii() { source "$CS/branch-naming.sh" || exit 1; expect_eq "$(describe_issue_title 'Café build fails — badly')" caf-build-fails-badly; }

run_tests "$@"
