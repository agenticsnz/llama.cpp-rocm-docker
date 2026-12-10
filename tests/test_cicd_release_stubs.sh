#!/usr/bin/env bash
# Tests for .cicd/scripts/check-matrix.sh and .cicd/scripts/push-image.sh: the default stubs that run when no hook is configured.
source "$(dirname "${BASH_SOURCE[0]}")/cicd_release_lib.sh"

# Tests that the default matrix hook approves a combination.
# Expected outcome: exit status 0.
# Gherkin:
#   Scenario: The default hook approves
#     Given MATRIX_SCRIPT is not set
#     When check-matrix.sh runs for a combination
#     Then it exits 0
test_default_hook_approves() { run "$CS/check-matrix.sh" --llamacpp a --rocm b --arch c; expect_status 0; }

# Tests that the default matrix hook warns that no matrix check was done.
# Expected outcome: stderr contains the phrase "no matrix check was done".
# Gherkin:
#   Scenario: The default hook warns that nothing was checked
#     Given MATRIX_SCRIPT is not set
#     When check-matrix.sh runs for a combination
#     Then stderr says no matrix check was done
test_default_hook_warns() { run "$CS/check-matrix.sh" --llamacpp a --rocm b --arch c; expect_stderr 'no matrix check was done'; }

# Tests that the default push script succeeds for an image tag.
# Expected outcome: exit status 0.
# Gherkin:
#   Scenario: The default push script succeeds
#     Given IMAGE_PUSH_SCRIPT is not set
#     When push-image.sh runs with an image tag
#     Then it exits 0
test_default_push_succeeds() { run "$CS/push-image.sh" registry/image:1; expect_status 0; }

# Tests that the default push script says on stderr that nothing was pushed.
# Expected outcome: stderr contains the phrase "nothing was pushed".
# Gherkin:
#   Scenario: The default push script says nothing was pushed
#     Given IMAGE_PUSH_SCRIPT is not set
#     When push-image.sh runs with an image tag
#     Then stderr says nothing was pushed
test_default_push_says_nothing_pushed() { run "$CS/push-image.sh" registry/image:1; expect_stderr 'nothing was pushed'; }

# Tests that the default push script accepts the overwrite flag before an image tag.
# Expected outcome: exit status 0.
# Gherkin:
#   Scenario: The default push script accepts the overwrite flag
#     Given IMAGE_PUSH_SCRIPT is not set
#     When push-image.sh runs with --overwrite-existing and an image tag
#     Then it exits 0
test_default_push_accepts_overwrite() { run "$CS/push-image.sh" --overwrite-existing registry/image:1; expect_status 0; }

# Tests that the default push script accepts the check flag before an image tag.
# Expected outcome: exit status 0.
# Gherkin:
#   Scenario: The default push script allows the check
#     Given IMAGE_PUSH_SCRIPT is not set
#     When push-image.sh runs with --check and an image tag
#     Then it exits 0
test_default_push_allows_check() { run "$CS/push-image.sh" --check registry/image:1; expect_status 0; }

run_tests "$@"
