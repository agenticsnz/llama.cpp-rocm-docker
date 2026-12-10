#!/usr/bin/env bash
# Tests for .cicd/scripts/build-release-images.sh in the push phases: checks before the builds, pushes after them and their reports.
source "$(dirname "${BASH_SOURCE[0]}")/cicd_release_lib.sh"

# Tests that each image is pushed once with all of its tags.
# Expected outcome: two push calls, each with two tags.
# Gherkin:
#   Scenario: Each image is pushed with its tags
#     Given two images with two tags each and every build succeeding
#     When the script runs with --push
#     Then IMAGE_PUSH_SCRIPT is called twice without --check, each time with one image's two tags
test_pushed_with_tags() {
    export STUB_TWO_TAGS=1; release --push
    expect_eq "$(pushes | wc -l)" 2; expect_eq "$(pushes | awk 'NF == 2' | wc -l)" 2
}

# Tests that a relative push script path is taken from the repository root, not the current directory.
# Expected outcome: the push script at hooks/push is called.
# Gherkin:
#   Scenario: A relative push path is taken from the repository root
#     Given IMAGE_PUSH_SCRIPT is a path relative to the repository root and the current directory is elsewhere
#     When the script runs with --push
#     Then that script is called
test_relative_push() {
    mkdir "$REPO/hooks"; cp "$IMAGE_PUSH_SCRIPT" "$REPO/hooks/push"; export IMAGE_PUSH_SCRIPT=hooks/push
    cd "$FIXTURE"; release --push; [ -n "$(pushes)" ] || fail "not called"
}

# Tests that nothing is pushed when --push is not given.
# Expected outcome: status 0 and no push log exists.
# Gherkin:
#   Scenario: Nothing is pushed without --push
#     Given every build succeeds
#     When the script runs
#     Then IMAGE_PUSH_SCRIPT is not called
test_no_push_flag() { release; expect_status 0; [ ! -e "$LOG/push" ] || fail called; }

# Tests that a failed build prevents every push, so only checks reach the push script.
# Expected outcome: no push call without --check.
# Gherkin:
#   Scenario: A failed build prevents all pushing
#     Given one of two builds fails
#     When the script runs with --push
#     Then IMAGE_PUSH_SCRIPT is only ever called with --check
test_build_failure_no_push() { export STUB_BUILD_FAIL=amd-10.1.0; release --push; expect_eq "$(pushes)" ''; }

# Tests that a failed push does not stop the push of the next image.
# Expected outcome: two push calls were made.
# Gherkin:
#   Scenario: A failed push does not stop the rest
#     Given the push of the first of two images fails
#     When the script runs with --push
#     Then the second image is still pushed
test_push_failure_continues() { export STUB_PUSH_FAIL=amd-7.14.1; release --push; expect_eq "$(pushes | wc -l)" 2; }

# Tests that one failed push makes the whole run fail and names the image.
# Expected outcome: status 1 and stderr names the failed image.
# Gherkin:
#   Scenario: A failed push fails the run
#     Given one push fails
#     When the script runs with --push
#     Then it exits 1 naming that image
test_push_failure_fails() { export STUB_PUSH_FAIL=amd-10.1.0; release --push; expect_status 1; expect_stderr 'Push failed: llamacpp-v0.5.0 amd-10.1.0 amd-gfx1200'; }

# Tests that every failed push is named in the closing report.
# Expected outcome: stderr names both failed images.
# Gherkin:
#   Scenario: Every failed push is listed
#     Given two of three pushes fail
#     When the script runs with --push
#     Then the closing report on stderr names both images
test_push_failures_listed() {
    write_manifest llamacpp-v0.5.0 'amd-7.14.1 amd-10.1.0 amd-10.2.0' amd-gfx1200; export STUB_PUSH_FAIL='amd-7.14.1 amd-10.2.0'; release --push
    expect_stderr 'Push failed: llamacpp-v0.5.0 amd-7.14.1 amd-gfx1200'; expect_stderr 'Push failed: llamacpp-v0.5.0 amd-10.2.0 amd-gfx1200'
}

# Tests that the closing report lists the image that was pushed, not only the one that failed.
# Expected outcome: stderr has a Pushed line for the image whose push succeeded.
# Gherkin:
#   Scenario: The report names the pushed images
#     Given one of two pushes fails
#     When the script runs with --push
#     Then stderr lists the other image as pushed
test_pushed_listed() { export STUB_PUSH_FAIL=amd-7.14.1; release --push; expect_stderr 'Pushed: llamacpp-v0.5.0 amd-10.1.0 amd-gfx1200'; }

# Tests that a missing push script is warned about before the first build starts.
# Expected outcome: the warning appears on stderr before the first building line.
# Gherkin:
#   Scenario: A missing push script is warned about before building
#     Given IMAGE_PUSH_SCRIPT names a file that does not exist
#     When the script runs with --push
#     Then stderr warns before the first build that nothing will be pushed
test_missing_push_warned() {
    export IMAGE_PUSH_SCRIPT="$FIXTURE/absent"; release --push
    [ "$(error_line 'nothing will be pushed')" -lt "$(error_line 'building ')" ] || fail order
}

# Tests that the missing push script warning is repeated after the last build.
# Expected outcome: the repeated warning appears on stderr after the last building line.
# Gherkin:
#   Scenario: The warning is repeated after the builds
#     Given IMAGE_PUSH_SCRIPT names a file that does not exist
#     When the script runs with --push
#     Then stderr warns after the last build that nothing was pushed
test_missing_push_repeated() {
    export IMAGE_PUSH_SCRIPT="$FIXTURE/absent"; release --push
    [ "$(error_line 'nothing was pushed')" -gt "$(grep -n 'building ' "$LOG/err" | tail -1 | cut -d: -f1)" ] || fail order
}

# Tests that a missing push script does not stop the builds.
# Expected outcome: both images are built.
# Gherkin:
#   Scenario: A missing push script does not stop the builds
#     Given IMAGE_PUSH_SCRIPT names a file that does not exist and a release with two images
#     When the script runs with --push
#     Then both images are built
test_missing_push_builds() { export IMAGE_PUSH_SCRIPT="$FIXTURE/absent"; release --push; expect_eq "$(build_count)" 2; }

# Tests that a missing push script does not fail the run when every build succeeds.
# Expected outcome: status 0.
# Gherkin:
#   Scenario: A missing push script does not fail the run
#     Given IMAGE_PUSH_SCRIPT names a file that does not exist and every build succeeds
#     When the script runs with --push
#     Then it exits 0
test_missing_push_succeeds() { export IMAGE_PUSH_SCRIPT="$FIXTURE/absent"; release --push; expect_status 0; }

# Tests that a push script that exists but is not executable stops the run before any build.
# Expected outcome: status 1 and no build ran.
# Gherkin:
#   Scenario: A push script that is not executable stops the run early
#     Given IMAGE_PUSH_SCRIPT names a file that is not executable
#     When the script runs with --push
#     Then it exits 1 and nothing is built
test_push_not_executable() { chmod -x "$IMAGE_PUSH_SCRIPT"; release --push; expect_status 1; expect_no_builds; }

# Tests that a dry run with --push warns that nothing will be pushed when the push script is missing.
# Expected outcome: stderr contains the phrase "nothing will be pushed".
# Gherkin:
#   Scenario: A dry run warns about a missing push script
#     Given IMAGE_PUSH_SCRIPT names a file that does not exist
#     When the script runs with --dry-run --push
#     Then stderr warns that nothing will be pushed
test_dry_run_missing_push() { export IMAGE_PUSH_SCRIPT="$FIXTURE/absent"; release --dry-run --push; expect_stderr 'nothing will be pushed'; }

# Tests that a dry run lists no push line when the push script is missing.
# Expected outcome: stdout has no line starting with push.
# Gherkin:
#   Scenario: A dry run lists no push without a push script
#     Given IMAGE_PUSH_SCRIPT names a file that does not exist
#     When the script runs with --dry-run --push
#     Then stdout has no push line
test_dry_run_no_push_line() { export IMAGE_PUSH_SCRIPT="$FIXTURE/absent"; release --dry-run --push; ! grep -q '^push ' "$LOG/out" || fail listed; }

# Tests that a dry run with --push stops when the push script is not executable.
# Expected outcome: status 1.
# Gherkin:
#   Scenario: A dry run rejects a push script that is not executable
#     Given IMAGE_PUSH_SCRIPT names a file that is not executable
#     When the script runs with --dry-run --push
#     Then it exits 1
test_dry_run_not_executable() { chmod -x "$IMAGE_PUSH_SCRIPT"; release --dry-run --push; expect_status 1; }

# Tests that a dry run with --push calls the push script only with --check.
# Expected outcome: status 0 and no push call without --check.
# Gherkin:
#   Scenario: A dry run pushes nothing
#     Given a release with two images
#     When the script runs with --dry-run --push
#     Then IMAGE_PUSH_SCRIPT is only ever called with --check
test_dry_run_pushes_nothing() { release --dry-run --push; expect_status 0; expect_eq "$(pushes)" ''; }

# Tests that --overwrite-existing is passed to the push script before the tags.
# Expected outcome: the push call starts with --overwrite-existing and then a registry tag.
# Gherkin:
#   Scenario: The overwrite flag is passed to the push script
#     Given a release with one image
#     When the script runs with --push --overwrite-existing
#     Then IMAGE_PUSH_SCRIPT receives --overwrite-existing before the tags
test_overwrite_passed() { release --push --overwrite-existing --pin-rocm amd-10.1.0; [[ "$(pushes)" == '--overwrite-existing registry/'* ]] || fail "$(pushes)"; }

# Tests that the push script does not receive --overwrite-existing unless it was asked for.
# Expected outcome: the push log has no --overwrite-existing.
# Gherkin:
#   Scenario: No overwrite flag is passed by default
#     Given a release with one image
#     When the script runs with --push
#     Then IMAGE_PUSH_SCRIPT does not receive --overwrite-existing
test_overwrite_not_passed() { release --push; ! grep -q -- --overwrite-existing "$LOG/push" || fail passed; }

# Tests that every image is checked with --check before the first build starts.
# Expected outcome: the first two events are check and the third is the first build start.
# Gherkin:
#   Scenario: Each image is checked before the first build
#     Given a release with two images
#     When the script runs with --push
#     Then IMAGE_PUSH_SCRIPT is called with --check for both before the first build
test_checked_first() { release --push; expect_eq "$(grep -v matrix "$LOG/events" | awk '{print $1}' | head -3 | paste -sd' ')" 'check check start'; }

# Tests that a refused check stops the run before any build.
# Expected outcome: status 1 and no build ran.
# Gherkin:
#   Scenario: A refused check stops the run before building
#     Given the check of one image fails
#     When the script runs with --push
#     Then it exits 1 and nothing is built
test_refused_check() { export STUB_CHECK_FAIL=amd-10.1.0; release --push; expect_status 1; expect_no_builds; }

# Tests that every refused check is named in the report.
# Expected outcome: stderr names both refused images.
# Gherkin:
#   Scenario: Every refused check is reported
#     Given the checks of two images fail
#     When the script runs with --push
#     Then stderr names both
test_all_refusals() {
    export STUB_CHECK_FAIL='amd-7.14.1 amd-10.1.0'; release --push
    expect_stderr 'Push refused: llamacpp-v0.5.0 amd-7.14.1 amd-gfx1200'; expect_stderr 'Push refused: llamacpp-v0.5.0 amd-10.1.0 amd-gfx1200'
}

# Tests that --check and --overwrite-existing are both passed to the push script before the tags.
# Expected outcome: the check call starts with --check --overwrite-existing and then a registry tag.
# Gherkin:
#   Scenario: The check receives the overwrite flag
#     Given a release with one image
#     When the script runs with --push --overwrite-existing
#     Then IMAGE_PUSH_SCRIPT receives --check --overwrite-existing before the tags
test_check_overwrite() { release --push --overwrite-existing --pin-rocm amd-10.1.0; [[ "$(checks)" == '--check --overwrite-existing registry/'* ]] || fail "$(checks)"; }

# Tests that a dry run with --push reports a refused check and stops with status 1.
# Expected outcome: status 1 and stderr names the refused image.
# Gherkin:
#   Scenario: A dry run reports a refused check
#     Given the check of one image fails
#     When the script runs with --dry-run --push
#     Then it exits 1 naming that image
test_dry_run_refusal() { export STUB_CHECK_FAIL=amd-10.1.0; release --dry-run --push; expect_status 1; expect_stderr 'Push refused: llamacpp-v0.5.0 amd-10.1.0 amd-gfx1200'; }

# Tests that the entry script uses the default push script when IMAGE_PUSH_SCRIPT is not set.
# Expected outcome: status 0 and the default script's message is on stderr.
# Gherkin:
#   Scenario: Without IMAGE_PUSH_SCRIPT the default push script is used
#     Given IMAGE_PUSH_SCRIPT is not set
#     When the script runs with --push
#     Then stderr holds the default script's message that nothing was pushed
test_default_push_used() { unset IMAGE_PUSH_SCRIPT; release --push; expect_status 0; expect_stderr 'no push script is configured'; }

# Tests that the default push script is not reported as missing.
# Expected outcome: stderr does not contain the phrase "does not exist".
# Gherkin:
#   Scenario: The default push script is not reported missing
#     Given IMAGE_PUSH_SCRIPT is not set
#     When the script runs with --push
#     Then stderr does not say the push script does not exist
test_default_push_present() { unset IMAGE_PUSH_SCRIPT; release --push; ! grep -q 'does not exist' "$LOG/err" || fail warned; }

# Tests that an interrupt during the pushes still reports the images already pushed.
# Expected outcome: status 1 and stderr lists the first image as pushed.
# Gherkin:
#   Scenario: An interrupted push run names the pushed images
#     Given the second of three pushes is interrupted
#     When the script runs with --push
#     Then stderr lists the first image as pushed
test_interrupted_push_pushed() {
    write_manifest llamacpp-v0.5.0 'amd-7.14.1 amd-10.1.0 amd-10.2.0' amd-gfx1200; export STUB_PUSH_INTERRUPT=amd-10.1.0
    release_with_signals --push; expect_status 1; expect_stderr 'Pushed: llamacpp-v0.5.0 amd-7.14.1 amd-gfx1200'
}

# Tests that an interrupt during the pushes lists the interrupted image and the later ones as not confirmed.
# Expected outcome: stderr lists the second and third images as not confirmed.
# Gherkin:
#   Scenario: An interrupted push run names the unconfirmed images
#     Given the second of three pushes is interrupted
#     When the script runs with --push
#     Then stderr lists the second and third images as not confirmed
test_interrupted_push_unconfirmed() {
    write_manifest llamacpp-v0.5.0 'amd-7.14.1 amd-10.1.0 amd-10.2.0' amd-gfx1200; export STUB_PUSH_INTERRUPT=amd-10.1.0
    release_with_signals --push
    expect_stderr 'Not confirmed: llamacpp-v0.5.0 amd-10.1.0 amd-gfx1200'; expect_stderr 'Not confirmed: llamacpp-v0.5.0 amd-10.2.0 amd-gfx1200'
}

run_tests "$@"
