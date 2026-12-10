#!/usr/bin/env bash
# Tests for .cicd/scripts/release-images.sh and .cicd/scripts/release-report.sh: calling build-rocm.sh, resolving tags and listing images.
source "$(dirname "${BASH_SOURCE[0]}")/cicd_release_lib.sh"

# Combination of the default fixture used by the build and tag tests.
COMBINATION='llamacpp-v0.5.0 amd-10.1.0 amd-gfx1200'

# Loads the image and report functions into the current shell, failing the test if either file is missing.
# The function sources release-images.sh and release-report.sh from the fixture scripts directory, which the fixture copied from the repository.
# It exists so that each test reads the same library files through one name.
# Parameters: none. Returns: status 0 after the functions are defined; exits 1 when either file cannot be sourced.
library() { source "$CS/release-images.sh" || exit 1; source "$CS/release-report.sh" || exit 1; }

# Tests that run_build_rocm passes the four configuration files and the flag to build-rocm.sh.
# Expected outcome: the stub records the combination, dry=1, verbose=0 and conf/build-config.env.
# Gherkin:
#   Scenario: build-rocm.sh receives the four files
#     Given a combination
#     When run_build_rocm runs with --dry-run
#     Then build-rocm.sh receives its three files, conf/build-config.env and the flag
test_build_arguments() {
    library; run_build_rocm "$COMBINATION" --dry-run > /dev/null
    expect_eq "$(cat "$LOG/build-rocm")" "$COMBINATION dry=1 verbose=0 config=conf/build-config.env"
}

# Tests that resolve_image_tags prints the single tag of a dry run.
# Expected outcome: the tag registry/image-llamacpp-v0.5.0-amd-10.1.0-amd-gfx1200:1.2.0-dev is printed.
# Gherkin:
#   Scenario: One tag is resolved
#     Given a dry run that prints one tag
#     When resolve_image_tags runs
#     Then it prints that tag
test_one_tag() { library; expect_eq "$(resolve_image_tags "$COMBINATION")" registry/image-llamacpp-v0.5.0-amd-10.1.0-amd-gfx1200:1.2.0-dev; }

# Tests that resolve_image_tags prints both tags of a dry run on one line.
# Expected outcome: the line holds two words.
# Gherkin:
#   Scenario: Two tags are resolved
#     Given a dry run that prints two tags
#     When resolve_image_tags runs
#     Then it prints both on one line
test_two_tags() { library; export STUB_TWO_TAGS=1; expect_eq "$(resolve_image_tags "$COMBINATION" | wc -w)" 2; }

# Tests that resolve_image_tags fails when the dry run exits with status 2.
# Expected outcome: status 1.
# Gherkin:
#   Scenario: A failed dry run resolves nothing
#     Given a dry run that exits 2
#     When resolve_image_tags runs
#     Then it fails
test_dry_run_failed() { library; export STUB_DRY_FAIL=amd-10.1.0; run resolve_image_tags "$COMBINATION"; expect_status 1; }

# Tests that resolve_image_tags fails when the dry run succeeds but prints no tag line.
# Expected outcome: status 1.
# Gherkin:
#   Scenario: A dry run without a tag resolves nothing
#     Given a dry run that exits 0 and prints no tag line
#     When resolve_image_tags runs
#     Then it fails
test_no_tag_line() { library; export STUB_NO_TAG=1; run resolve_image_tags "$COMBINATION"; expect_status 1; }

# Tests that find_shared_tag prints a tag that appears twice in its input.
# Expected outcome: the repeated tag a is printed.
# Gherkin:
#   Scenario: A repeated tag is found
#     Given the tags a, b and a
#     When find_shared_tag reads them
#     Then it prints a
test_repeated_tag() { library; expect_eq "$(printf 'a\nb\na\n' | find_shared_tag)" a; }

# Tests that find_shared_tag fails when every tag in its input is different.
# Expected outcome: status 1.
# Gherkin:
#   Scenario: Different tags are not shared
#     Given the tags a and b
#     When find_shared_tag reads them
#     Then it fails
test_different_tags() { library; ! printf 'a\nb\n' | find_shared_tag || fail found; }

# Tests that find_shared_tag fails when its input holds no tags.
# Expected outcome: status 1.
# Gherkin:
#   Scenario: No tags are not shared
#     Given no tags
#     When find_shared_tag reads them
#     Then it fails
test_no_tags() { library; ! find_shared_tag < /dev/null || fail found; }

# Tests that report_images writes one line per combination under the given heading to standard error.
# Expected outcome: a Pushed line for each of the two combinations.
# Gherkin:
#   Scenario: Each image is listed under its heading
#     Given two combinations
#     When report_images runs with the heading Pushed
#     Then stderr has a Pushed line for each
test_images_listed() { library; run report_images Pushed 'a b c' 'd e f'; expect_eq "$(cat "$LOG/err")" $'Pushed: a b c\nPushed: d e f'; }

# Tests that report_images writes nothing when no combination is given.
# Expected outcome: empty stderr.
# Gherkin:
#   Scenario: No images give no lines
#     Given no combinations
#     When report_images runs
#     Then stderr is empty
test_no_images_listed() { library; run report_images Pushed; expect_eq "$(cat "$LOG/err")" ''; }

# Tests that resolve_image_tags fails when a --tag line does not have exactly a flag and one image reference.
# Expected outcome: status 1, because a reference split by a space is a configuration error, not a tag.
# Gherkin:
#   Scenario: A malformed tag line is a configuration error
#     Given build-rocm.sh prints a tag line with a space inside the reference
#     When resolve_image_tags runs
#     Then it fails
test_malformed_tag_line() { library; export STUB_SPACED_TAG=1; run resolve_image_tags "$COMBINATION"; expect_status 1; }

run_tests "$@"
