#!/usr/bin/env bash
# Tests for .cicd/scripts/release-hooks.sh: resolving hook paths, calling the matrix hook and calling the push script.
source "$(dirname "${BASH_SOURCE[0]}")/cicd_release_lib.sh"

# Loads the release hook functions into the current shell, failing the test if the file is missing.
# The function sources release-hooks.sh from the fixture scripts directory, which the fixture copied from the repository.
# It exists so that each test reads the same library file through one name.
# Parameters: none. Returns: status 0 after the functions are defined; exits 1 when the file cannot be sourced.
library() { source "$CS/release-hooks.sh" || exit 1; }

# Runs check_matrix against the fixture matrix stub for the default test combination.
# The function passes the matrix stub path, a verbose setting and the combination llamacpp-v0.5.0, amd-10.1.0 and amd-gfx1200.
# Each test sets its failure variables before calling it, so the stub's answer is known in advance.
# Parameters: $1 is the verbose setting, yes or no. Returns: the status of check_matrix, stored in STATUS by run.
matrix() { run check_matrix "$MATRIX_SCRIPT" "$1" llamacpp-v0.5.0 amd-10.1.0 amd-gfx1200; }

# Runs run_push_script against the fixture push stub with the given flags and tags.
# The function passes the push stub path followed by every argument, so the first two are the check and overwrite settings.
# Each test uses it to check which flags and tags the push stub receives.
# Parameters: $@ are the check setting, the overwrite setting and the image tags. Returns: the status of run_push_script, stored in STATUS by run.
push() { run run_push_script "$IMAGE_PUSH_SCRIPT" "$@"; }

# Tests that resolve_hook_path prints the default when the value is empty.
# Expected outcome: /defaults/hook is printed.
# Gherkin:
#   Scenario: An unset hook uses the default
#     Given an empty value and the default /defaults/hook
#     When resolve_hook_path runs
#     Then it prints /defaults/hook
test_default_path() { library; expect_eq "$(resolve_hook_path '' /defaults/hook)" /defaults/hook; }

# Tests that resolve_hook_path makes a relative value absolute against the current directory.
# Expected outcome: the current directory followed by hooks/matrix is printed.
# Gherkin:
#   Scenario: A relative hook path is made absolute
#     Given the value hooks/matrix
#     When resolve_hook_path runs
#     Then it prints that path under the current directory
test_relative_path() { library; expect_eq "$(resolve_hook_path hooks/matrix /defaults/hook)" "$PWD/hooks/matrix"; }

# Tests that resolve_hook_path keeps an absolute value unchanged.
# Expected outcome: /opt/hook is printed.
# Gherkin:
#   Scenario: An absolute hook path is kept
#     Given the value /opt/hook
#     When resolve_hook_path runs
#     Then it prints /opt/hook
test_absolute_path() { library; expect_eq "$(resolve_hook_path /opt/hook /defaults/hook)" /opt/hook; }

# Tests that check_matrix returns status 0 when the hook says the combination is compatible.
# Expected outcome: status 0.
# Gherkin:
#   Scenario: A compatible answer is status 0
#     Given a hook that exits 0
#     When check_matrix runs
#     Then its status is 0
test_compatible() { library; matrix no; expect_status 0; }

# Tests that check_matrix passes on a warning written by a compatible hook.
# Expected outcome: status 0 with the warning on stderr.
# Gherkin:
#   Scenario: A compatible answer passes on the hook's warning
#     Given a hook that exits 0 and writes a warning to stderr
#     When check_matrix runs
#     Then stderr holds the warning
test_compatible_warning() { library; export STUB_MATRIX_STDERR=careful; matrix no; expect_status 0; expect_stderr careful; }

# Tests that check_matrix returns status 3 and prints nothing when the hook says incompatible and verbose is off.
# Expected outcome: status 3 with empty stderr.
# Gherkin:
#   Scenario: An incompatible answer is silent
#     Given a hook that exits 3 and verbose no
#     When check_matrix runs
#     Then its status is 3 and stderr is empty
test_incompatible_silent() { library; export STUB_INCOMPATIBLE=amd-10.1.0; matrix no; expect_status 3; expect_eq "$(cat "$LOG/err")" ''; }

# Tests that check_matrix explains an incompatible combination on stderr when verbose is on.
# Expected outcome: stderr contains the combination and the hook's reason.
# Gherkin:
#   Scenario: An incompatible answer is explained when verbose
#     Given a hook that exits 3 and verbose yes
#     When check_matrix runs
#     Then stderr holds the combination and the reason
test_incompatible_verbose() { library; export STUB_INCOMPATIBLE=amd-10.1.0; matrix yes; expect_stderr 'Skipped llamacpp-v0.5.0 amd-10.1.0 amd-gfx1200: incompatible. unsupported pair'; }

# Tests that check_matrix returns status 1 when the hook fails with any status other than 0 or 3.
# Expected outcome: status 1.
# Gherkin:
#   Scenario: Another status is a failed check
#     Given a hook that exits 1
#     When check_matrix runs
#     Then its status is 1
test_check_failed() { library; export STUB_MATRIX_ERROR=amd-10.1.0 STUB_MATRIX_ERROR_STATUS=1; matrix no; expect_status 1; }

# Tests that run_push_script passes only the tags when neither flag is set.
# Expected outcome: the push stub receives the two tags and nothing else.
# Gherkin:
#   Scenario: The push script receives only the tags
#     Given check no and overwrite no
#     When run_push_script runs with two tags
#     Then the script receives those two tags
test_push_plain() { library; push no no a:1 a:latest; expect_eq "$(cat "$LOG/push")" 'a:1 a:latest'; }

# Tests that run_push_script passes --check before the tags when the check is set.
# Expected outcome: the push stub receives --check and then the tag.
# Gherkin:
#   Scenario: The push script receives the check flag
#     Given check yes and overwrite no
#     When run_push_script runs
#     Then the script receives --check before the tags
test_push_check() { library; push yes no a:1; expect_eq "$(cat "$LOG/push")" '--check a:1'; }

# Tests that run_push_script passes --overwrite-existing before the tags when only the overwrite is set.
# Expected outcome: the push stub receives --overwrite-existing and then the tag.
# Gherkin:
#   Scenario: The push script receives only the overwrite flag
#     Given check no and overwrite yes
#     When run_push_script runs
#     Then the script receives --overwrite-existing before the tags
test_push_overwrite_only() { library; push no yes a:1; expect_eq "$(cat "$LOG/push")" '--overwrite-existing a:1'; }

# Tests that run_push_script passes both flags, in order, before the tags when both are set.
# Expected outcome: the push stub receives --check --overwrite-existing and then the tag.
# Gherkin:
#   Scenario: The push script receives both flags
#     Given check yes and overwrite yes
#     When run_push_script runs
#     Then the script receives --check --overwrite-existing before the tags
test_push_both_flags() { library; push yes yes a:1; expect_eq "$(cat "$LOG/push")" '--check --overwrite-existing a:1'; }

# Tests that run_push_script runs a push script whose path contains a space.
# Expected outcome: status 0 and the push stub receives the tag.
# Gherkin:
#   Scenario: A push script path may contain spaces
#     Given the push script is in a directory whose name has a space
#     When run_push_script runs
#     Then the script is called
test_push_path_with_spaces() {
    library; mkdir "$FIXTURE/push dir"; cp "$IMAGE_PUSH_SCRIPT" "$FIXTURE/push dir/push"
    run run_push_script "$FIXTURE/push dir/push" no no a:1; expect_status 0; expect_eq "$(cat "$LOG/push")" a:1
}

run_tests "$@"
