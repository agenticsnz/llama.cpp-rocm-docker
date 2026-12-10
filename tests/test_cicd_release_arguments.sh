#!/usr/bin/env bash
# Tests for .cicd/scripts/release-arguments.sh: reading the release command line and storing pin values.
source "$(dirname "${BASH_SOURCE[0]}")/cicd_release_lib.sh"

# Loads the release argument functions into the current shell, failing the test if the file is missing.
# The function sources release-arguments.sh from the fixture scripts directory, which the fixture copied from the repository.
# It exists so that each test reads the same library file through one name.
# Parameters: none. Returns: status 0 after the functions are defined; exits 1 when the file cannot be sourced.
library() { source "$CS/release-arguments.sh" || exit 1; }

# Tests that apply_release_arguments with no arguments leaves the pins empty and every switch set to no.
# Expected outcome: each pin is empty and each switch is no.
# Gherkin:
#   Scenario: No arguments give the defaults
#     Given no arguments
#     When apply_release_arguments reads them
#     Then the pins are empty and every switch is no
test_defaults() { library; apply_release_arguments; expect_eq "$PIN_LLAMACPP|$PIN_ROCM|$PIN_ARCH|$PUSH|$OVERWRITE_EXISTING|$DRY_RUN|$VERBOSE|$SHOW_HELP" '|||no|no|no|no|no'; }

# Tests that apply_release_arguments stores every pin and sets every switch when all are given.
# Expected outcome: each variable holds the value or yes given for it.
# Gherkin:
#   Scenario: Every flag is read
#     Given all three pins and every switch
#     When apply_release_arguments reads them
#     Then each variable holds its value
test_every_flag() {
    library; apply_release_arguments --pin-llamacpp a --pin-rocm b --pin-arch c --push --overwrite-existing --dry-run --verbose --help
    expect_eq "$PIN_LLAMACPP|$PIN_ROCM|$PIN_ARCH|$PUSH|$OVERWRITE_EXISTING|$DRY_RUN|$VERBOSE|$SHOW_HELP" 'a|b|c|yes|yes|yes|yes|yes'
}

# Tests that apply_release_arguments rejects an argument it does not know with status 2.
# Expected outcome: the function returns status 2.
# Gherkin:
#   Scenario: An unknown argument is rejected by the reader
#     Given the argument --tag-latest
#     When apply_release_arguments reads it
#     Then its status is 2
test_reader_rejects_unknown() { library; local status=0; apply_release_arguments --tag-latest 2> /dev/null || status=$?; expect_eq "$status" 2; }

# Tests that apply_release_arguments rejects --overwrite-existing when --push is not also given.
# Expected outcome: the function returns status 2.
# Gherkin:
#   Scenario: The reader rejects an overwrite without a push
#     Given the argument --overwrite-existing alone
#     When apply_release_arguments reads it
#     Then its status is 2
test_reader_rejects_overwrite_alone() { library; local status=0; apply_release_arguments --overwrite-existing 2> /dev/null || status=$?; expect_eq "$status" 2; }

# Tests that apply_pin stores a value in the named variable.
# Expected outcome: the variable holds the value amd-10.1.0.
# Gherkin:
#   Scenario: A pin value is stored
#     Given an unset pin variable
#     When apply_pin stores amd-10.1.0
#     Then the variable holds it
test_pin_stored() { library; local pin=''; apply_pin pin --pin-rocm amd-10.1.0; expect_eq "$pin" amd-10.1.0; }

# Tests that apply_pin rejects an empty value with status 2.
# Expected outcome: the function returns status 2.
# Gherkin:
#   Scenario: An empty pin value is rejected
#     Given an unset pin variable
#     When apply_pin receives an empty value
#     Then its status is 2
test_pin_empty() { library; local pin='' status=0; apply_pin pin --pin-rocm '' 2> /dev/null || status=$?; expect_eq "$status" 2; }

# Tests that apply_pin rejects a second value for a pin variable that is already set, with status 2.
# Expected outcome: the function returns status 2.
# Gherkin:
#   Scenario: A second value for a pin is rejected
#     Given a pin variable that is already set
#     When apply_pin receives another value
#     Then its status is 2
test_pin_twice() { library; local pin=first status=0; apply_pin pin --pin-rocm second 2> /dev/null || status=$?; expect_eq "$status" 2; }

# Tests that apply_pin refuses a value that starts with a dash, so a flag is never stored as a pin value.
# Expected outcome: the function returns status 2 and the pin variable stays empty.
# Gherkin:
#   Scenario: A pin value that starts with a dash is refused
#     Given an unset pin variable
#     When apply_pin receives the value -x
#     Then its status is 2
test_pin_dash_value() { library; local pin='' status=0; apply_pin pin --pin-rocm -x 2> /dev/null || status=$?; expect_eq "$status" 2; expect_eq "$pin" ''; }

run_tests "$@"
