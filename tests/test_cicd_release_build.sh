#!/usr/bin/env bash
# Tests for .cicd/scripts/build-release-images.sh in the build phase: which combinations are built, failures, signals and verbose.
source "$(dirname "${BASH_SOURCE[0]}")/cicd_release_lib.sh"

# Tests that every combination of the manifest is built when no pin is given.
# Expected outcome: four real builds, one per combination.
# Gherkin:
#   Scenario: Every combination is built without pins
#     Given one llama.cpp version, two ROCm versions and two architectures in the manifest
#     When the script runs
#     Then build-rocm.sh builds four images, one per combination
test_every_combination() { write_manifest llamacpp-v0.5.0 'amd-7.14.1 amd-10.1.0' 'amd-gfx1100 amd-gfx1200'; release; expect_eq "$(build_count)" 4; }

# Tests that a pinned ROCm version is the only ROCm version built.
# Expected outcome: two real builds, both with amd-10.1.0.
# Gherkin:
#   Scenario: A pinned axis uses only its value
#     Given the manifest lists amd-7.14.1 and amd-10.1.0 and two architectures
#     When the script runs with --pin-rocm amd-10.1.0
#     Then two images are built, both with conf/amd-10.1.0.env
test_pinned_axis() {
    write_manifest llamacpp-v0.5.0 'amd-7.14.1 amd-10.1.0' 'amd-gfx1100 amd-gfx1200'; release --pin-rocm amd-10.1.0
    expect_eq "$(build_count)" 2; expect_eq "$(real_builds | grep -c ' amd-10.1.0 ')" 2
}

# Tests that three pins select exactly one combination for the build.
# Expected outcome: one real build with the three pinned values.
# Gherkin:
#   Scenario: Three pins build one image
#     Given a manifest with several values on every axis
#     When the script runs with all three pins
#     Then exactly the pinned combination is built
test_three_pins() {
    write_manifest 'llamacpp-v0.5.0 llamacpp-v0.6.0' 'amd-7.14.1 amd-10.1.0' 'amd-gfx1100 amd-gfx1200'
    release --pin-llamacpp llamacpp-v0.6.0 --pin-rocm amd-10.1.0 --pin-arch amd-gfx1100
    expect_eq "$(real_builds)" 'llamacpp-v0.6.0 amd-10.1.0 amd-gfx1100'
}

# Tests that a combination the matrix hook skips is not built.
# Expected outcome: only the other combination is built.
# Gherkin:
#   Scenario: An incompatible combination is not built
#     Given the hook exits 3 for one of two combinations
#     When the script runs
#     Then only the other is built
test_incompatible_not_built() { export STUB_INCOMPATIBLE=amd-7.14.1; release; expect_eq "$(real_builds)" 'llamacpp-v0.5.0 amd-10.1.0 amd-gfx1200'; }

# Tests that a skipped combination does not make the run fail when another combination builds.
# Expected outcome: status 0.
# Gherkin:
#   Scenario: A skip does not fail the run
#     Given the hook exits 3 for one of two combinations and the other builds
#     When the script runs
#     Then it exits 0
test_skip_succeeds() { export STUB_INCOMPATIBLE=amd-7.14.1; release; expect_status 0; }

# Tests that a failed build does not stop the next build from starting.
# Expected outcome: two real builds were started.
# Gherkin:
#   Scenario: A failed build does not stop the rest
#     Given the first of two builds fails
#     When the script runs
#     Then the second is still built
test_failure_continues() { export STUB_BUILD_FAIL=amd-7.14.1; release; expect_eq "$(build_count)" 2; }

# Tests that one failed build makes the whole run fail.
# Expected outcome: status 1.
# Gherkin:
#   Scenario: Any failed build fails the run
#     Given one of two builds fails
#     When the script runs
#     Then it exits 1
test_failure_fails_run() { export STUB_BUILD_FAIL=amd-10.1.0; release; expect_status 1; }

# Tests that every failed build is named in the closing report.
# Expected outcome: stderr has a Build failed line for each of the two failed combinations.
# Gherkin:
#   Scenario: Every failed build is listed
#     Given two of three builds fail
#     When the script runs
#     Then the closing report on stderr names both combinations
test_failures_listed() {
    write_manifest llamacpp-v0.5.0 'amd-7.14.1 amd-10.1.0 amd-10.2.0' amd-gfx1200; export STUB_BUILD_FAIL='amd-7.14.1 amd-10.2.0'; release
    expect_stderr 'Build failed: llamacpp-v0.5.0 amd-7.14.1 amd-gfx1200'; expect_stderr 'Build failed: llamacpp-v0.5.0 amd-10.2.0 amd-gfx1200'
}

# Tests that the closing failure report is written to standard error and not to standard output.
# Expected outcome: stderr has the Build failed line and stdout does not.
# Gherkin:
#   Scenario: Reports go to stderr
#     Given one of two builds fails
#     When the script runs
#     Then the failure report is on stderr and not on stdout
test_report_stream() { export STUB_BUILD_FAIL=amd-10.1.0; release; expect_stderr 'Build failed'; ! grep -q 'Build failed' "$LOG/out" || fail stdout; }

# Tests that the run succeeds when every build succeeds.
# Expected outcome: status 0 and two real builds.
# Gherkin:
#   Scenario: All builds succeeding exits 0
#     Given every build succeeds
#     When the script runs
#     Then it exits 0
test_all_succeed() { release; expect_status 0; expect_eq "$(build_count)" 2; }

# Tests that builds run one after another, each ending before the next starts.
# Expected outcome: the build events read start, end, start, end.
# Gherkin:
#   Scenario: Images are built one at a time
#     Given a release with two images
#     When the script runs
#     Then the second build starts after the first has ended
test_one_at_a_time() { release; expect_eq "$(grep -v matrix "$LOG/events" | awk '{print $1}' | paste -sd' ')" 'start end start end'; }

# Tests that an interrupt during a build stops the run before the next build starts.
# Expected outcome: one real build was started.
# Gherkin:
#   Scenario: An interrupt stops the run
#     Given the first of two builds is interrupted with SIGINT
#     When the script runs
#     Then the second build is not started
test_interrupt_stops() { export STUB_INTERRUPT=amd-7.14.1; release_with_signals; expect_eq "$(build_count)" 1; }

# Tests that an interrupted run does not report success.
# Expected outcome: status 1.
# Gherkin:
#   Scenario: An interrupted run does not succeed
#     Given a build is interrupted with SIGINT
#     When the script runs
#     Then it exits 1
test_interrupt_fails() { export STUB_INTERRUPT=amd-10.1.0; release_with_signals; expect_status 1; }

# Tests that a termination signal during a build stops the run before the next build starts.
# Expected outcome: status 1 and one real build was started.
# Gherkin:
#   Scenario: A termination signal stops the run
#     Given the script receives SIGTERM during the first of two builds
#     When that build ends
#     Then the second build is not started
test_terminate_stops() { export STUB_TERMINATE=amd-7.14.1; release_with_signals; expect_status 1; expect_eq "$(build_count)" 1; }

# Tests that --verbose is passed on to the real build-rocm.sh call.
# Expected outcome: the build log records verbose=1 for a real build.
# Gherkin:
#   Scenario: Verbose reaches the build
#     Given a release with one image
#     When the script runs with --verbose
#     Then the real build-rocm.sh call includes --verbose
test_verbose_build() { release --verbose --pin-rocm amd-10.1.0; grep -q ' dry=0 verbose=1 ' "$LOG/build-rocm" || fail "not passed"; }

# Tests that a build which reads all of standard input does not stop the remaining builds.
# Expected outcome: status 0 and two real builds.
# Gherkin:
#   Scenario: Work that reads standard input skips nothing
#     Given the hook and each build read all of standard input
#     When the script runs on two combinations
#     Then both are built
test_stdin_not_swallowed() { export STUB_READ_STDIN=1; release; expect_status 0; expect_eq "$(build_count)" 2; }

# Tests that data piped into the release script does not reach the hooks or the builds.
# Expected outcome: the stdin log written by the stubs is empty.
# Gherkin:
#   Scenario: Hooks and builds receive no input
#     Given data is piped into the script and the hooks and builds read standard input
#     When the script runs with --push
#     Then they receive nothing
test_children_get_no_input() {
    export STUB_READ_STDIN=1; printf 'data\n' | "$RELEASE" --push > "$LOG/out" 2> "$LOG/err"
    expect_eq "$(cat "$LOG/stdin")" ''
}

# Tests that an interrupted build is not reported as a failed build.
# Expected outcome: stderr has no Build failed line.
# Gherkin:
#   Scenario: An interrupt is not counted as a failed build
#     Given the first of two builds is interrupted with SIGINT
#     When the script runs
#     Then stderr reports no failed build
test_interrupt_not_a_failure() { export STUB_INTERRUPT=amd-7.14.1; release_with_signals; ! grep -q 'Build failed' "$LOG/err" || fail counted; }

run_tests "$@"
