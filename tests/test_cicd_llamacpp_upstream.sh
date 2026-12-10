#!/usr/bin/env bash
# Tests for .cicd/scripts/llamacpp-upstream.sh: release tag form, upstream tag lookups and the web UI bundle check.
source "$(dirname "${BASH_SOURCE[0]}")/cicd_test_lib.sh"

SHA=d81235049384534c167caea52b85a694f6103d14
lib() { source "$CS/llamacpp-upstream.sh" || exit 1; }

# Tests that a vX.Y.Z release tag is accepted.
# Expected outcome: is_release_tag succeeds for v0.6.0.
# Gherkin:
#   Scenario: A vX.Y.Z tag is accepted
#     Given the string v0.6.0
#     When is_release_tag checks it
#     Then it succeeds
test_release_tag_accepted() { lib; is_release_tag v0.6.0 || fail rejected; }

# Tests that a path is not accepted as a release tag.
# Expected outcome: is_release_tag fails for ../v0.6.0.
# Gherkin:
#   Scenario: A path is not a release tag
#     Given the string ../v0.6.0
#     When is_release_tag checks it
#     Then it fails
test_path_rejected() { lib; ! is_release_tag ../v0.6.0 || fail accepted; }

# Tests that an annotated release tag resolves to the commit on its peeled line.
# Expected outcome: resolve_release_commit prints the SHA of the ^{} line.
# Gherkin:
#   Scenario: An annotated release tag resolves to its commit
#     Given v0.6.0 has a ^{} line
#     When resolve_release_commit v0.6.0 runs
#     Then it prints the SHA of the ^{} line
test_annotated_release() { lib; expect_eq "$(resolve_release_commit v0.6.0)" "$SHA"; }

# Tests that a lightweight release tag, with no peeled line, resolves to its own commit.
# Expected outcome: resolve_release_commit prints the SHA of the tag line.
# Gherkin:
#   Scenario: A lightweight release tag resolves
#     Given v0.6.0 has no ^{} line
#     When resolve_release_commit v0.6.0 runs
#     Then it prints the SHA of the tag line
test_lightweight_release() {
    lib; printf '%s\trefs/tags/v0.6.0\n' "$SHA" > "$STUB_TAGS_FILE"
    expect_eq "$(resolve_release_commit v0.6.0)" "$SHA"
}

# Tests that an unknown release tag does not resolve.
# Expected outcome: resolve_release_commit fails for v9.9.9.
# Gherkin:
#   Scenario: An unknown release tag does not resolve
#     Given upstream has no tag v9.9.9
#     When resolve_release_commit v9.9.9 runs
#     Then it fails
test_unknown_release() { lib; ! resolve_release_commit v9.9.9 || fail resolved; }

# Tests that a failed upstream query does not resolve a release tag.
# Expected outcome: resolve_release_commit fails when git ls-remote fails.
# Gherkin:
#   Scenario: A failed query does not resolve
#     Given git ls-remote fails
#     When resolve_release_commit v0.6.0 runs
#     Then it fails
test_resolve_query_failure() { lib; export STUB_LSREMOTE_FAIL=1; ! resolve_release_commit v0.6.0 || fail resolved; }

# Tests that the single build tag on a commit is found.
# Expected outcome: find_build_tag prints b11429.
# Gherkin:
#   Scenario: The build tag on the commit is found
#     Given the commit carries only b11429
#     When find_build_tag runs
#     Then it prints b11429
test_one_build_tag() { lib; expect_eq "$(find_build_tag "$SHA")" b11429; }

# Tests that the highest build number on a commit wins when several are present.
# Expected outcome: find_build_tag prints b11429 rather than b9999.
# Gherkin:
#   Scenario: Several build tags give the highest number
#     Given the commit carries b9999 and b11429
#     When find_build_tag runs
#     Then it prints b11429
test_highest_build_tag() { lib; printf '%s\trefs/tags/b9999\n' "$SHA" >> "$STUB_TAGS_FILE"; expect_eq "$(find_build_tag "$SHA")" b11429; }

# Tests that an annotated build tag is found through its peeled line.
# Expected outcome: find_build_tag prints b12000.
# Gherkin:
#   Scenario: An annotated build tag is found
#     Given b12000 is annotated and its ^{} line names the commit
#     When find_build_tag runs
#     Then it prints b12000
test_annotated_build_tag() {
    lib; printf '%s\trefs/tags/b12000\n%s\trefs/tags/b12000^{}\n' 2222222222222222222222222222222222222222 "$SHA" >> "$STUB_TAGS_FILE"
    expect_eq "$(find_build_tag "$SHA")" b12000
}

# Tests that a commit with no build tag yields no build tag.
# Expected outcome: find_build_tag fails for a commit no bNNNN tag names.
# Gherkin:
#   Scenario: A commit with no build tag finds none
#     Given no bNNNN tag names the commit
#     When find_build_tag runs
#     Then it fails
test_no_build_tag() { lib; ! find_build_tag 3333333333333333333333333333333333333333 || fail found; }

# Tests that a 302 answer from the bundle URL passes the check, and that the URL asked for is the bundle's.
# Expected outcome: ui_bundle_resolves succeeds and the request names resolve/b11429/dist.tar.gz.sha256.
# Gherkin:
#   Scenario: A 302 answer resolves the bundle
#     Given the bundle URL answers 302
#     When ui_bundle_resolves b11429 runs
#     Then it succeeds
test_bundle_302() { lib; ui_bundle_resolves b11429 || fail rejected; grep -qF 'resolve/b11429/dist.tar.gz.sha256' "$LOG/curl" || fail url; }

# Tests that any answer other than 302 from the bundle URL fails the check.
# Expected outcome: ui_bundle_resolves fails when the URL answers 404.
# Gherkin:
#   Scenario: Another answer does not resolve the bundle
#     Given the bundle URL answers 404
#     When ui_bundle_resolves b11429 runs
#     Then it fails
test_bundle_404() { lib; export STUB_CURL_CODE=404; ! ui_bundle_resolves b11429 || fail accepted; }

run_tests "$@"
