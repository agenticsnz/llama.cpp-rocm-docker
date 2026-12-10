#!/usr/bin/env bash
# Isolated tests for .cicd/scripts/version-commit.sh: unstaging, manifest restore and discard, each called directly.
source "$(dirname "${BASH_SOURCE[0]}")/cicd_test_lib.sh"

VF=conf/llamacpp-v0.6.0.env
# Runs one function from version-commit.sh in a fresh bash, with the fixture's stubbed PATH.
call_helper() { run bash -c 'source "$1/version-commit.sh"; shift; "$@"' _ "$CS" "$@"; }

# Tests that unstage_version_files succeeds when git reset works.
# Expected outcome: exit status 0.
# Gherkin:
#   Scenario: An index that cannot be restored is reported
#     Given a commit hook that locks the index and rejects the commit
#     When add-llamacpp-version.sh v0.6.0 123 runs
#     Then stderr says the files may still be staged and names them
test_unstage_succeeds() { call_helper unstage_version_files "$VF" build-conf/project-release.yaml; expect_status 0; }

# Tests that unstage_version_files reports both paths by name when git reset fails.
# Expected outcome: exit status 1, and stderr says the files may still be staged and names both paths.
# Gherkin:
#   Scenario: An index that cannot be restored is reported
#     Given a commit hook that locks the index and rejects the commit
#     When add-llamacpp-version.sh v0.6.0 123 runs
#     Then stderr says the files may still be staged and names them
test_unstage_reports_failure() {
    export STUB_GIT_FAIL=reset
    call_helper unstage_version_files "$VF" build-conf/project-release.yaml
    expect_status 1; expect_stderr 'may still be staged'; expect_stderr "$VF"; expect_stderr build-conf/project-release.yaml
}

# Tests that restore_manifest_from_head replaces the manifest with its HEAD content and leaves no temporary file.
# Expected outcome: exit status 0, the manifest equals HEAD, and build-conf holds only the manifest.
# Gherkin:
#   Scenario: A manifest that cannot be restored is not emptied
#     Given the commit is rejected and reading the manifest from HEAD fails
#     When add-llamacpp-version.sh v0.6.0 123 runs
#     Then the manifest is not empty
test_restore_succeeds() {
    echo '# local' >> "$MANIFEST"
    call_helper restore_manifest_from_head build-conf/project-release.yaml
    expect_status 0; git diff --quiet HEAD -- build-conf || fail "manifest not restored"
    expect_eq "$(ls -A build-conf | paste -sd' ')" project-release.yaml
}

# Tests that restore_manifest_from_head reports a failed read from HEAD on stderr.
# Expected outcome: exit status 1 and stderr says the manifest was not restored.
# Gherkin:
#   Scenario: A manifest that cannot be restored is reported
#     Given the commit is rejected and reading the manifest from HEAD fails
#     When add-llamacpp-version.sh v0.6.0 123 runs
#     Then stderr says the manifest was not restored
test_restore_reports_failure() {
    echo '# local' >> "$MANIFEST"; export STUB_GIT_FAIL=show
    call_helper restore_manifest_from_head build-conf/project-release.yaml
    expect_status 1; expect_stderr 'was not restored'
}

# Tests that a failed read from HEAD leaves the manifest as it was, not empty, and removes the temporary file.
# Expected outcome: exit status 1, the manifest keeps its uncommitted change, and build-conf holds only the manifest.
# Gherkin:
#   Scenario: A manifest that cannot be restored is not emptied
#     Given the commit is rejected and reading the manifest from HEAD fails
#     When add-llamacpp-version.sh v0.6.0 123 runs
#     Then the manifest is not empty
test_restore_failure_keeps_manifest() {
    echo '# local' >> "$MANIFEST"; local before; before="$(cat "$MANIFEST")"; export STUB_GIT_FAIL=show
    call_helper restore_manifest_from_head build-conf/project-release.yaml
    expect_status 1; expect_eq "$(cat "$MANIFEST")" "$before"
    expect_eq "$(ls -A build-conf | paste -sd' ')" project-release.yaml
}

# Tests that discard_version_addition removes an uncommitted version file and restores the manifest.
# Expected outcome: exit status 0, the version file absent, and the manifest equal to HEAD.
# Gherkin:
#   Scenario: A failed commit leaves no trace
#     Given a pre-commit hook that rejects every commit
#     When add-llamacpp-version.sh v0.6.0 123 runs
#     Then it exits 1, the manifest is unchanged and conf/llamacpp-v0.6.0.env does not exist
test_discard_removes_uncommitted() {
    echo keep > "$VF"; echo '# local' >> "$MANIFEST"
    call_helper discard_version_addition "$VF" build-conf/project-release.yaml
    expect_status 0; expect_absent "$VF"; git diff --quiet HEAD -- build-conf || fail "manifest not restored"
}

# Tests that discard_version_addition keeps a version file that HEAD already contains, so committed work is never deleted.
# Expected outcome: exit status 0 and the version file still present.
# Gherkin:
#   Scenario: A failed commit leaves no trace
#     Given a pre-commit hook that rejects every commit
#     When add-llamacpp-version.sh v0.6.0 123 runs
#     Then it exits 1, the manifest is unchanged and conf/llamacpp-v0.6.0.env does not exist
test_discard_keeps_committed() {
    echo keep > "$VF"; git add -- "$VF"; git commit -qm committed
    call_helper discard_version_addition "$VF" build-conf/project-release.yaml
    expect_status 0; [ -f "$VF" ] || fail "committed file removed"
}

# Tests that discard_version_addition returns 0 and reports the files when git reset fails.
# Expected outcome: exit status 0 and stderr says the files may still be staged and names them.
# Gherkin:
#   Scenario: An index that cannot be restored is reported
#     Given a commit hook that locks the index and rejects the commit
#     When add-llamacpp-version.sh v0.6.0 123 runs
#     Then stderr says the files may still be staged and names them
test_discard_returns_zero_on_lock() {
    export STUB_GIT_FAIL=reset; echo '# local' >> "$MANIFEST"
    call_helper discard_version_addition "$VF" build-conf/project-release.yaml
    expect_status 0; expect_stderr 'may still be staged'
}

run_tests "$@"
