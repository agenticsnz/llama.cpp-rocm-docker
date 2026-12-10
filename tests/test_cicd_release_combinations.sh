#!/usr/bin/env bash
# Tests for .cicd/scripts/release-combinations.sh: reading manifest axis values, applying pins and forming combinations.
source "$(dirname "${BASH_SOURCE[0]}")/cicd_release_lib.sh"

# Loads the release combination functions into the current shell, failing the test if the file is missing.
# The function sources release-combinations.sh from the fixture scripts directory, which the fixture copied from the repository.
# It exists so that each test reads the same library file through one name.
# Parameters: none. Returns: status 0 after the functions are defined; exits 1 when the file cannot be sourced.
library() { source "$CS/release-combinations.sh" || exit 1; }

# Tests that list_axis_values prints every value of an axis when no pin is given.
# Expected outcome: both ROCm values are printed, in manifest order.
# Gherkin:
#   Scenario: Listed values are printed
#     Given two ROCm versions in the manifest
#     When list_axis_values runs without a pin
#     Then it prints both
test_values_listed() { library; expect_eq "$(list_axis_values amd-rocm '' | paste -sd,)" amd-7.14.1,amd-10.1.0; }

# Tests that list_axis_values prints only the pin when the pin is one of the listed values.
# Expected outcome: exactly amd-10.1.0 is printed.
# Gherkin:
#   Scenario: A listed pin is the only value
#     Given two ROCm versions in the manifest
#     When list_axis_values runs with the pin amd-10.1.0
#     Then it prints only amd-10.1.0
test_pin_only_value() { library; expect_eq "$(list_axis_values amd-rocm amd-10.1.0)" amd-10.1.0; }

# Tests that a pin matching only the start of a listed value is refused.
# Expected outcome: status 1 with stderr naming amd-10.1.
# Gherkin:
#   Scenario: Part of a value is not a listed pin
#     Given the manifest lists amd-10.1.0
#     When list_axis_values runs with the pin amd-10.1
#     Then it fails naming amd-10.1
test_partial_pin() { library; run list_axis_values amd-rocm amd-10.1; expect_status 1; expect_stderr amd-10.1; }

# Tests that list_axis_values fails for an axis that has no values in the manifest.
# Expected outcome: status 1.
# Gherkin:
#   Scenario: An axis with no values fails
#     Given the manifest lists no architecture
#     When list_axis_values runs for amd-arch
#     Then it fails
test_axis_empty() { library; write_manifest llamacpp-v0.5.0 amd-10.1.0 ''; run list_axis_values amd-arch ''; expect_status 1; }

# Tests that list_axis_values fails when the manifest file is missing.
# Expected outcome: status 1.
# Gherkin:
#   Scenario: An unreadable manifest fails
#     Given the manifest file is missing
#     When list_axis_values runs
#     Then it fails
test_manifest_missing() { library; rm "$MANIFEST"; run list_axis_values amd-rocm ''; expect_status 1; }

# Tests that list_combinations forms a single combination from one value per axis.
# Expected outcome: one line reading "a b c".
# Gherkin:
#   Scenario: One value per axis gives one combination
#     Given one value on each axis
#     When list_combinations runs
#     Then it prints one combination
test_one_combination() { library; expect_eq "$(list_combinations a b c)" 'a b c'; }

# Tests that list_combinations forms every combination, ordered by llama.cpp, then ROCm, then architecture.
# Expected outcome: four lines, "a b d", "a b e", "a c d" and "a c e" in that order.
# Gherkin:
#   Scenario: Several values give every combination in order
#     Given one llama.cpp value, two ROCm values and two architectures
#     When list_combinations runs
#     Then it prints four combinations ordered by ROCm then architecture
test_many_combinations() { library; expect_eq "$(list_combinations a $'b\nc' $'d\ne' | paste -sd,)" 'a b d,a b e,a c d,a c e'; }

# Tests that list_combinations prints nothing when one axis has no values.
# Expected outcome: empty output.
# Gherkin:
#   Scenario: An empty list gives no combination
#     Given no architecture values
#     When list_combinations runs
#     Then it prints nothing
test_no_combination() { library; expect_eq "$(list_combinations a b '')" ''; }

# Tests that list_axis_values fails when the manifest tool prints a value but then exits with status 1.
# Expected outcome: status 1, because a manifest that cannot be read is never treated as a list of values.
# Gherkin:
#   Scenario: A failing manifest tool stops the run
#     Given the manifest tool prints a value and exits 1
#     When list_axis_values runs
#     Then it fails
test_manifest_tool_fails() {
    printf '#!/bin/sh\necho amd-10.1.0\nexit 1\n' > "$REPO/scripts/release_manifest_tool.sh"
    library; run list_axis_values amd-rocm ''; expect_status 1
}

run_tests "$@"
