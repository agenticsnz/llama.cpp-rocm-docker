#!/usr/bin/env bash
# Tests docs/release-build-guide.md and the README link to it: every flag, the exit statuses, both hook contracts and the README link.
source "$(dirname "${BASH_SOURCE[0]}")/cicd_release_lib.sh"

# Path of the release build guide in the repository being tested.
GUIDE="$SRC/docs/release-build-guide.md"

# Prints the lines of one second-level section of the guide, without the heading itself.
# The function reads the guide with awk, starting after the heading that matches the name and stopping at the next second-level heading.
# It prints nothing when the heading is absent, so an assertion on the section then fails.
# Parameters: $1 is the heading text after "## ". Returns: status 0 with the section lines on standard output.
section() { awk -v heading="## $1" '$0 == heading {found=1; next} /^## / {found=0} found' "$GUIDE"; }

# Tests that the guide names every flag that the script's --help output lists.
# Expected outcome: each flag shown by --help appears somewhere in the guide.
# Gherkin:
#   Scenario: The guide documents every flag
#     Given the flags the script's --help output lists
#     When docs/release-build-guide.md is read
#     Then it names each of them
test_guide_flags() {
    # Flag being checked against the guide.
    local flag
    release --help
    for flag in $(grep -oE -- '--[a-z-]+' "$LOG/out" | sort -u); do grep -qF -- "$flag" "$GUIDE" || fail "$flag"; done
}

# Tests that the guide's exit status table has a row for each of the statuses 0, 1 and 2.
# Expected outcome: three table rows in the Exit status section.
# Gherkin:
#   Scenario: The guide documents the exit statuses
#     Given docs/release-build-guide.md
#     When its exit status table is read
#     Then it has rows for 0, 1 and 2
test_guide_statuses() { expect_eq "$(section 'Exit status' | grep -cE '^\| (0|1|2) ')" 3; }

# Tests that the matrix hook section gives the variable, the call, and the meanings of statuses 0 and 3.
# Expected outcome: the section names MATRIX_SCRIPT, the three options and the rows for 0 and 3.
# Gherkin:
#   Scenario: The guide documents the matrix hook contract
#     Given docs/release-build-guide.md
#     When its matrix hook section is read
#     Then it gives MATRIX_SCRIPT, the three parameters and the meanings of statuses 0 and 3
test_guide_matrix() {
    # Text that the matrix hook section must contain.
    local text
    for text in MATRIX_SCRIPT --llamacpp --rocm --arch '| 0 |' '| 3 |'; do section 'Matrix hook' | grep -qF -- "$text" || fail "$text"; done
}

# Tests that the push script section gives the variable, the check flag and the overwrite flag.
# Expected outcome: the section names IMAGE_PUSH_SCRIPT, --check and --overwrite-existing.
# Gherkin:
#   Scenario: The guide documents the push script contract
#     Given docs/release-build-guide.md
#     When its push script section is read
#     Then it gives IMAGE_PUSH_SCRIPT, --check and --overwrite-existing
test_guide_push() {
    # Text that the push script section must contain.
    local text
    for text in IMAGE_PUSH_SCRIPT --check --overwrite-existing; do section 'Push script' | grep -qF -- "$text" || fail "$text"; done
}

# Tests that the push script section states which tags may always be overwritten.
# Expected outcome: the section contains the sentence about latest and -dev tags.
# Gherkin:
#   Scenario: The guide documents which tags may be overwritten
#     Given docs/release-build-guide.md
#     When its push script section is read
#     Then it says latest and -dev tags may always be overwritten
test_guide_overwrite_rule() { section 'Push script' | grep -qF '`latest` and `-dev` tags may always be overwritten' || fail missing; }

# Tests that the README links to the release build guide.
# Expected outcome: the README contains a link whose target is docs/release-build-guide.md.
# Gherkin:
#   Scenario: The README links the guide
#     Given README.md
#     When its links are read
#     Then one points to docs/release-build-guide.md
test_readme_link() { grep -qF '](docs/release-build-guide.md)' "$SRC/README.md" || fail missing; }

# Tests that the exit status section names the INT and TERM signals that give status 1.
# Expected outcome: the Exit status section contains both INT and TERM.
# Gherkin:
#   Scenario: The guide names the signals that give status 1
#     Given docs/release-build-guide.md
#     When its exit status section is read
#     Then it names INT and TERM
test_guide_signals() { section 'Exit status' | grep -q 'INT' && section 'Exit status' | grep -q 'TERM' || fail missing; }

# Tests that the guide states the yq version the manifest reading needs.
# Expected outcome: the guide contains the text "yq v4". The plan's first alternative, a backslash-escaped backtick inside single quotes, never matches the guide, so this check relies on the second alternative.
# Gherkin:
#   Scenario: The guide names the yq requirement
#     Given docs/release-build-guide.md
#     When it is read
#     Then it says yq v4 is required
test_guide_yq() { grep -qF 'yq\` v4' "$GUIDE" || grep -qF 'yq v4' "$GUIDE" || fail missing; }

# Tests that the guide says what input and output the hooks and push script receive and send.
# Expected outcome: the guide contains the phrases "no standard input" and "sent to stderr".
# Gherkin:
#   Scenario: The guide says how hook input and output are handled
#     Given docs/release-build-guide.md
#     When it is read
#     Then it says hooks get no standard input and their standard output goes to stderr
test_guide_hook_streams() { grep -qF 'no standard input' "$GUIDE" && grep -qF 'sent to stderr' "$GUIDE" || fail missing; }

run_tests "$@"
