#!/usr/bin/env bash
# Tests for .cicd/scripts/build-release-images.sh up to the dry run: arguments, pins, hooks, tags and the listing.
source "$(dirname "${BASH_SOURCE[0]}")/cicd_release_lib.sh"

# Tests that --help prints the usage on standard output and exits 0.
# Expected outcome: status 0 and the usage names the --pin-rocm flag on stdout.
# Gherkin:
#   Scenario: Help prints usage
#     Given any release
#     When the script runs with --help
#     Then it exits 0 with usage on stdout
test_help() { release --help; expect_status 0; grep -qF -- --pin-rocm "$LOG/out" || fail usage; }

# Tests that an unknown argument is a usage error.
# Expected outcome: status 2 with the usage on stderr.
# Gherkin:
#   Scenario: An unknown argument is a usage error
#     Given a release with one image
#     When the script runs with --tag-latest
#     Then it exits 2 with usage on stderr
test_unknown_argument() { release --tag-latest; expect_status 2; expect_stderr Usage; }

# Tests that a pin given as the last argument, with no value, is a usage error.
# Expected outcome: status 2 with the usage on stderr.
# Gherkin:
#   Scenario: A pin without a value is a usage error
#     Given a release with one image
#     When the script runs with --pin-rocm as the last argument
#     Then it exits 2 with usage on stderr
test_pin_without_value() { release --pin-rocm; expect_status 2; expect_stderr Usage; }

# Tests that the same pin given twice is a usage error.
# Expected outcome: status 2 with the usage on stderr.
# Gherkin:
#   Scenario: A repeated pin is a usage error
#     Given the manifest lists amd-7.14.1 and amd-10.1.0
#     When the script runs with --pin-rocm amd-7.14.1 --pin-rocm amd-10.1.0
#     Then it exits 2 with usage on stderr
test_repeated_pin() { release --pin-rocm amd-7.14.1 --pin-rocm amd-10.1.0; expect_status 2; expect_stderr Usage; }

# Tests that --overwrite-existing without --push is a usage error.
# Expected outcome: status 2 with the usage on stderr.
# Gherkin:
#   Scenario: The overwrite flag without --push is a usage error
#     Given a release with one image
#     When the script runs with --overwrite-existing and without --push
#     Then it exits 2 with usage on stderr
test_overwrite_without_push() { release --overwrite-existing; expect_status 2; expect_stderr Usage; }

# Tests that a pin the manifest does not list stops the run before any build.
# Expected outcome: status 1, stderr names amd-10.2.0 and no build ran.
# Gherkin:
#   Scenario: A pin outside the manifest stops the run
#     Given the manifest does not list amd-10.2.0
#     When the script runs with --pin-rocm amd-10.2.0
#     Then it exits 1 naming amd-10.2.0 and nothing is built
test_pin_outside() { release --pin-rocm amd-10.2.0; expect_status 1; expect_stderr amd-10.2.0; expect_no_builds; }

# Tests that a bad pin is refused before the matrix hook or build-rocm.sh is called.
# Expected outcome: neither the matrix log nor the build log exists.
# Gherkin:
#   Scenario: A bad pin is found before anything else
#     Given the manifest does not list amd-10.2.0
#     When the script runs with --pin-rocm amd-10.2.0
#     Then neither the matrix hook nor build-rocm.sh is called
test_bad_pin_first() { release --pin-rocm amd-10.2.0; [ ! -e "$LOG/matrix" ] && [ ! -e "$LOG/build-rocm" ] || fail called; }

# Tests that an axis with no values in the manifest stops the run before any build.
# Expected outcome: status 1 and no build ran.
# Gherkin:
#   Scenario: An empty axis stops the run
#     Given the manifest lists no architecture
#     When the script runs
#     Then it exits 1 and nothing is built
test_empty_axis() { write_manifest llamacpp-v0.5.0 amd-10.1.0 ''; release; expect_status 1; expect_no_builds; }

# Tests that the matrix hook receives the manifest values of the combination as options.
# Expected outcome: the hook log holds one line with the llama.cpp, ROCm and architecture options.
# Gherkin:
#   Scenario: The hook receives the manifest values
#     Given the combination llamacpp-v0.5.0, amd-10.1.0 and amd-gfx1200
#     When the script checks it
#     Then MATRIX_SCRIPT receives --llamacpp llamacpp-v0.5.0 --rocm amd-10.1.0 --arch amd-gfx1200
test_hook_values() { release --dry-run --pin-rocm amd-10.1.0; expect_eq "$(cat "$LOG/matrix")" '--llamacpp llamacpp-v0.5.0 --rocm amd-10.1.0 --arch amd-gfx1200'; }

# Tests that the matrix hook is called once for a single combination in a dry run.
# Expected outcome: the hook log has one line.
# Gherkin:
#   Scenario: The hook runs in a dry run
#     Given a release with one image
#     When the script runs with --dry-run
#     Then MATRIX_SCRIPT is called once
test_hook_in_dry_run() { release --dry-run --pin-rocm amd-10.1.0; expect_eq "$(wc -l < "$LOG/matrix")" 1; }

# Tests that a relative matrix hook path is taken from the repository root, not the current directory.
# Expected outcome: status 0 and the relative hook was called.
# Gherkin:
#   Scenario: A relative hook path is taken from the repository root
#     Given MATRIX_SCRIPT is a path relative to the repository root and the current directory is elsewhere
#     When the script runs
#     Then that hook is called
test_relative_hook() {
    mkdir "$REPO/hooks"; cp "$MATRIX_SCRIPT" "$REPO/hooks/matrix"; export MATRIX_SCRIPT=hooks/matrix
    cd "$FIXTURE"; release --dry-run; expect_status 0; [ -s "$LOG/matrix" ] || fail "not called"
}

# Tests that a warning written to stderr by the matrix hook is shown to the caller.
# Expected outcome: stderr holds the warning.
# Gherkin:
#   Scenario: Hook warnings are shown
#     Given the hook exits 0 and writes a warning to stderr
#     When the script runs
#     Then stderr holds the warning
test_hook_warning() { export STUB_MATRIX_STDERR=careful; release --dry-run; expect_stderr careful; }

# Tests that an error written to stderr by a failed matrix hook is shown to the caller.
# Expected outcome: stderr holds the message.
# Gherkin:
#   Scenario: Hook errors are shown
#     Given the hook exits 1 and writes a message to stderr
#     When the script runs
#     Then stderr holds the message
test_hook_error() { export STUB_MATRIX_STDERR=broken STUB_MATRIX_ERROR=amd-7.14.1 STUB_MATRIX_ERROR_STATUS=1; release --dry-run; expect_stderr broken; }

# Tests that a line the matrix hook writes to stdout does not reach the dry run listing.
# Expected outcome: every line of stdout starts with build.
# Gherkin:
#   Scenario: Hook output stays out of the listing
#     Given the hook writes a line to stdout
#     When the script runs with --dry-run
#     Then stdout holds only build lines
test_hook_output() { export STUB_MATRIX_STDOUT=noise; release --dry-run; expect_eq "$(grep -vc '^build ' "$LOG/out")" 0; }

# Tests that a skipped combination is not named on stderr when verbose is off.
# Expected outcome: neither the combination nor the reason appears on stderr.
# Gherkin:
#   Scenario: A skip is silent by default
#     Given the hook exits 3 with a reason for one combination
#     When the script runs without --verbose
#     Then stderr holds neither the combination nor the reason
test_skip_silent() { export STUB_INCOMPATIBLE=amd-7.14.1; release --dry-run; ! grep -qE 'amd-7.14.1|unsupported pair' "$LOG/err" || fail reported; }

# Tests that a skipped combination is named with its reason on stderr when verbose is on.
# Expected outcome: stderr names amd-7.14.1 and the reason.
# Gherkin:
#   Scenario: A skip is reported with --verbose
#     Given the hook exits 3 with a reason for one combination
#     When the script runs with --verbose
#     Then stderr names the combination and gives the reason
test_skip_verbose() { export STUB_INCOMPATIBLE=amd-7.14.1; release --dry-run --verbose; expect_stderr 'amd-7.14.1'; expect_stderr 'unsupported pair'; }

# Tests that skipping every combination fails the run instead of approving an empty set.
# Expected outcome: status 1 saying nothing is left to build.
# Gherkin:
#   Scenario: Nothing left to build fails the run
#     Given the hook exits 3 for every combination
#     When the script runs
#     Then it exits 1 saying nothing is left to build
test_nothing_left() { export STUB_INCOMPATIBLE='amd-7.14.1 amd-10.1.0'; release; expect_status 1; expect_stderr 'nothing is left to build'; }

# Tests that a hook which exits 2 for one combination is a failed check that stops the run before any build.
# Expected outcome: status 1 and no build ran.
# Gherkin:
#   Scenario: A failed check stops the run
#     Given the hook exits 2 for the second combination
#     When the script runs
#     Then it exits 1 and nothing is built
test_failed_check() { export STUB_MATRIX_ERROR=amd-10.1.0; release; expect_status 1; expect_no_builds; }

# Tests that a hook which exits 1 is a failed check that stops the run before any build.
# Expected outcome: status 1 and no build ran.
# Gherkin:
#   Scenario: A hook that exits 1 is a failed check
#     Given the hook exits 1 for a combination
#     When the script runs
#     Then it exits 1 and nothing is built
test_hook_exit_one() { export STUB_MATRIX_ERROR=amd-7.14.1 STUB_MATRIX_ERROR_STATUS=1; release; expect_status 1; expect_no_builds; }

# Tests that a matrix hook path naming no file stops the run before any build.
# Expected outcome: status 1 and no build ran.
# Gherkin:
#   Scenario: A missing hook script stops the run
#     Given MATRIX_SCRIPT names a file that does not exist
#     When the script runs
#     Then it exits 1 and nothing is built
test_missing_hook() { export MATRIX_SCRIPT="$FIXTURE/absent"; release; expect_status 1; expect_no_builds; }

# Tests that the image tags in the listing are the tags the real build-rocm.sh prints for the combination.
# Expected outcome: status 0 and one build line with the ghcr.io tag ending in :1.2.0-dev.
# Gherkin:
#   Scenario: Tags come from build-rocm.sh
#     Given a release version 1.2.0 with is_dev true
#     When the script runs with --dry-run against the real build-rocm.sh
#     Then each image is listed with the tag build-rocm.sh prints for it, ending in :1.2.0-dev
test_real_tags() {
    use_real_build_rocm; release --dry-run --pin-rocm amd-10.1.0; expect_status 0
    expect_eq "$(cat "$LOG/out")" 'build llamacpp-v0.5.0 amd-10.1.0 amd-gfx1200: ghcr.io/agenticsnz/llama.cpp-v0.5.0-amd-10.1.0-gfx1200:1.2.0-dev'
}

# Tests that a dry run failing for one combination stops the run before any build.
# Expected outcome: status 1 and no build ran.
# Gherkin:
#   Scenario: A configuration error stops before any build
#     Given the second combination fails build-rocm.sh --dry-run
#     When the script runs
#     Then it exits 1 and nothing is built
test_configuration_error() { export STUB_DRY_FAIL=amd-10.1.0; release; expect_status 1; expect_no_builds; }

# Tests that every combination whose dry run fails is named, not only the first.
# Expected outcome: stderr names both failing combinations.
# Gherkin:
#   Scenario: Every configuration error is reported
#     Given two combinations fail build-rocm.sh --dry-run
#     When the script runs
#     Then stderr names both
test_all_configuration_errors() { export STUB_DRY_FAIL='amd-7.14.1 amd-10.1.0'; release; expect_stderr amd-7.14.1; expect_stderr amd-10.1.0; }

# Tests that two combinations resolving to the same image tag stop the run before any build.
# Expected outcome: status 1, stderr names the shared tag and no build ran.
# Gherkin:
#   Scenario: A shared tag stops the run
#     Given two combinations resolve to the same image tag
#     When the script runs
#     Then it exits 1 naming the tag and nothing is built
test_shared_tag() { export STUB_SHARED_TAG=1; release; expect_status 1; expect_stderr registry/shared; expect_no_builds; }

# Tests that a dry run prints one build line per image with its tags.
# Expected outcome: two build lines, each ending in a :1.2.0-dev tag.
# Gherkin:
#   Scenario: A dry run lists each image
#     Given a release with two images
#     When the script runs with --dry-run
#     Then stdout has one build line per image with its tags
test_dry_run_lists() { release --dry-run; expect_eq "$(grep -c '^build llamacpp-v0.5.0 .*: registry/image-.*:1.2.0-dev$' "$LOG/out")" 2; }

# Tests that a dry run calls build-rocm.sh only with --dry-run.
# Expected outcome: status 0 and no real build ran.
# Gherkin:
#   Scenario: A dry run builds nothing
#     Given a release with two images
#     When the script runs with --dry-run
#     Then build-rocm.sh is only ever called with --dry-run
test_dry_run_builds_nothing() { release --dry-run; expect_status 0; expect_no_builds; }

# Tests that a dry run with --push prints one push line per image.
# Expected outcome: two push lines on stdout.
# Gherkin:
#   Scenario: A dry run with --push lists the pushes
#     Given a release with two images
#     When the script runs with --dry-run --push
#     Then stdout has one push line per image
test_dry_run_push_lines() { release --dry-run --push; expect_eq "$(grep -c '^push registry/image-' "$LOG/out")" 2; }

# Tests that the release script finds the repository holding it when run from another directory.
# Expected outcome: status 0 and two build lines.
# Gherkin:
#   Scenario: The script works from any directory
#     Given the current directory is outside the repository
#     When the script runs with --dry-run by its full path
#     Then it lists the images of the repository holding it
test_other_directory() { cd "$FIXTURE"; release --dry-run; expect_status 0; expect_eq "$(grep -c '^build ' "$LOG/out")" 2; }

# Tests that the entry script uses the default matrix hook when MATRIX_SCRIPT is not set.
# Expected outcome: status 0 and the default hook's warning that no check was done is on stderr.
# Gherkin:
#   Scenario: Without MATRIX_SCRIPT the default hook is used
#     Given MATRIX_SCRIPT is not set
#     When the script runs with --dry-run
#     Then stderr holds the default hook's warning that no check was done
test_default_hook_used() { unset MATRIX_SCRIPT; release --dry-run; expect_status 0; expect_stderr 'no matrix check was done'; }

# Tests that a pin whose value starts with a dash is treated as a missing value, so the next flag is not taken as the pin.
# Expected outcome: status 2 with the usage on stderr.
# Gherkin:
#   Scenario: A pin followed by a flag is a usage error
#     Given a release with one image
#     When the script runs with --pin-rocm --push
#     Then it exits 2 with usage on stderr
test_pin_followed_by_flag() { release --pin-rocm --push; expect_status 2; expect_stderr Usage; }

run_tests "$@"
