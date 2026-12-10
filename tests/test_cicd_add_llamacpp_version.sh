#!/usr/bin/env bash
# Tests for .cicd/scripts/add-llamacpp-version.sh: checks, pinning, commit and the failure paths that leave no trace.
source "$(dirname "${BASH_SOURCE[0]}")/cicd_test_lib.sh"

VF=conf/llamacpp-v0.6.0.env
add() { run "$CS/add-llamacpp-version.sh" "${1:-v0.6.0}" "${2:-123}"; }
key() { grep "^$1=" "$REPO/$VF" | cut -d= -f2; }
listed() { "$REPO/scripts/release_manifest_tool.sh" --list llama-cpp | paste -sd' '; }
expect_failed() { expect_status 1; expect_clean_failure; }

# Tests that a missing issue number is a usage error.
# Expected outcome: exit status 2 with usage on stderr.
# Gherkin:
#   Scenario: add-llamacpp-version.sh without an issue number is a usage error
#     Given a repository with a clean manifest
#     When add-llamacpp-version.sh v0.6.0 runs
#     Then it exits 2 with usage on stderr
test_no_issue() { run "$CS/add-llamacpp-version.sh" v0.6.0; expect_status 2; expect_stderr Usage; }

# Tests that running with no arguments is a usage error.
# Expected outcome: exit status 2 with usage on stderr.
# Gherkin:
#   Scenario: add-llamacpp-version.sh without any argument is a usage error
#     Given a repository with a clean manifest
#     When add-llamacpp-version.sh runs with no arguments
#     Then it exits 2 with usage on stderr
test_no_arguments() { run "$CS/add-llamacpp-version.sh"; expect_status 2; expect_stderr Usage; }

# Tests that a non-numeric issue number is rejected as a usage error.
# Expected outcome: exit status 2 with usage on stderr.
# Gherkin:
#   Scenario: add-llamacpp-version.sh rejects a non-numeric issue number
#     Given a repository with a clean manifest
#     When add-llamacpp-version.sh v0.6.0 abc runs
#     Then it exits 2 with usage on stderr
test_non_numeric() { add v0.6.0 abc; expect_status 2; expect_stderr Usage; }

# Tests that a usage error makes no call to gh or to the upstream git query.
# Expected outcome: neither the gh log nor the upstream git log is written.
# Gherkin:
#   Scenario: A usage error calls nothing
#     Given stubbed gh and git ls-remote that record their calls
#     When add-llamacpp-version.sh v0.6.0 runs
#     Then neither stub records a call
test_usage_error_calls_nothing() { run "$CS/add-llamacpp-version.sh" v0.6.0; expect_absent "$LOG/gh"; expect_absent "$LOG/upstream-git"; }

# Tests that a malformed release tag stops the script as a usage error with no file written.
# Expected outcome: exit status 2, and the repository is unchanged.
# Gherkin:
#   Scenario: A malformed release tag stops the script
#     Given the release tag argument is "../v0.6.0"
#     When add-llamacpp-version.sh "../v0.6.0" 123 runs
#     Then it exits 2 and no file is written
test_malformed_tag() { add ../v0.6.0; expect_status 2; expect_clean_failure; }

# Tests that the bNNNN tag on the release commit is written into the version file.
# Expected outcome: exit status 0 and HF_UI_VERSION=b11429.
# Gherkin:
#   Scenario: The bNNNN tag on the release commit is pinned
#     Given upstream v0.6.0 resolves to commit d8123504, which carries only b11429
#     When add-llamacpp-version.sh v0.6.0 123 runs
#     Then the version file contains HF_UI_VERSION=b11429
test_build_tag_pinned() { add; expect_status 0; expect_eq "$(key HF_UI_VERSION)" b11429; }

# Tests that a tag listed without a peeled line still resolves to the build tag on its commit.
# Expected outcome: exit status 0 and HF_UI_VERSION=b11429.
# Gherkin:
#   Scenario: A tag without a peeled ref is still resolved
#     Given upstream lists v0.6.0 with no ^{} line, pointing at a commit that carries b11429
#     When add-llamacpp-version.sh v0.6.0 123 runs
#     Then the version file contains HF_UI_VERSION=b11429
test_lightweight_tag() { sed -i '/v0.6.0^{}/d;s/^69ecae[0-9a-f]*/d81235049384534c167caea52b85a694f6103d14/' "$STUB_TAGS_FILE"; add; expect_eq "$(key HF_UI_VERSION)" b11429; }

# Tests that the highest build number on the release commit is the one written.
# Expected outcome: HF_UI_VERSION is b11429 rather than b9999.
# Gherkin:
#   Scenario: The highest of several build tags wins
#     Given the release commit carries b9999 and b11429
#     When add-llamacpp-version.sh v0.6.0 123 runs
#     Then the version file contains HF_UI_VERSION=b11429
test_highest_tag() { printf 'd81235049384534c167caea52b85a694f6103d14\trefs/tags/b9999\n' >> "$STUB_TAGS_FILE"; add; expect_eq "$(key HF_UI_VERSION)" b11429; }

# Tests that llama.cpp is never cloned, so the only upstream command is ls-remote.
# Expected outcome: exit status 0 and the upstream commands recorded are all ls-remote.
# Gherkin:
#   Scenario: llama.cpp is not cloned
#     Given a stubbed git that records its llama.cpp commands
#     When add-llamacpp-version.sh v0.6.0 123 succeeds
#     Then the only upstream command recorded is ls-remote
test_no_clone() { add; expect_status 0; expect_eq "$(awk '{print $1}' "$LOG/upstream-git" | sort -u)" ls-remote; }

# Tests that a bundle URL answering 302 passes the check and the script succeeds.
# Expected outcome: exit status 0.
# Gherkin:
#   Scenario: A bundle that answers 302 passes the check
#     Given the bundle URL for b11429 answers 302
#     When add-llamacpp-version.sh v0.6.0 123 runs
#     Then it exits 0
test_bundle_passes() { add; expect_status 0; }

# Tests that the bundle redirect is not followed, so a 404 at the redirect target does not fail the check.
# Expected outcome: exit status 0, because the curl stub answers 404 only when asked to follow.
# Gherkin:
#   Scenario: The redirect is not followed
#     Given the bundle URL for b11429 answers 302 to a URL that answers 404
#     When add-llamacpp-version.sh v0.6.0 123 runs
#     Then it exits 0
test_redirect_not_followed() { add; expect_status 0; }

# Tests that a bundle URL answering something other than 302 stops the script with the build tag named.
# Expected outcome: exit status 1 with b11429 on stderr, and no file written.
# Gherkin:
#   Scenario: A bundle that does not answer 302 stops the script
#     Given the bundle URL for b11429 answers 404
#     When add-llamacpp-version.sh v0.6.0 123 runs
#     Then it exits 1 with b11429 named on stderr
test_bundle_404() { export STUB_CURL_CODE=404; add; expect_failed; expect_stderr b11429; }

# Tests that a bundle request with no response stops the script and writes no file.
# Expected outcome: exit status 1 and no file written.
# Gherkin:
#   Scenario: A bundle request with no response stops the script
#     Given the request for the bundle URL times out
#     When add-llamacpp-version.sh v0.6.0 123 runs
#     Then it exits 1 and no file is written
test_bundle_timeout() { export STUB_CURL_TIMEOUT=1; add; expect_failed; }

# Tests that a release tag unknown upstream stops the script with the tag named.
# Expected outcome: exit status 1 with v9.9.9 on stderr.
# Gherkin:
#   Scenario: A release tag unknown upstream stops the script
#     Given upstream has no tag v9.9.9
#     When add-llamacpp-version.sh v9.9.9 123 runs
#     Then it exits 1 with v9.9.9 named on stderr
test_unknown_tag() { add v9.9.9; expect_failed; expect_stderr v9.9.9; }

# Tests that a failed upstream query stops the script and writes no file.
# Expected outcome: exit status 1 and no file written.
# Gherkin:
#   Scenario: A failed upstream query stops the script
#     Given git ls-remote cannot reach upstream
#     When add-llamacpp-version.sh v0.6.0 123 runs
#     Then it exits 1 and no file is written
test_query_failure() { export STUB_LSREMOTE_FAIL=1; add; expect_failed; }

# Tests that a release commit with no bNNNN tag stops the script and writes no file.
# Expected outcome: exit status 1 and no file written.
# Gherkin:
#   Scenario: A release commit with no build tag stops the script
#     Given the release commit carries no bNNNN tag
#     When add-llamacpp-version.sh v0.6.0 123 runs
#     Then it exits 1 and no file is written
test_no_build_tag() { sed -i '/b11429/d' "$STUB_TAGS_FILE"; add; expect_failed; }

# Tests that the version file written by the script equals the rendered template for the same values.
# Expected outcome: the file matches render_version_file's output for v0.6.0, issue 123, port 8080, commit d8123504, tag b11429.
# Gherkin:
#   Scenario: The version file matches the template
#     Given upstream v0.6.0 is commit d8123504 with tag b11429
#     And the UTC date is 2026-12-09
#     And conf/llamacpp-v0.5.0.env sets LLAMA_ARG_PORT=8080
#     When add-llamacpp-version.sh v0.6.0 123 runs
#     Then conf/llamacpp-v0.6.0.env equals the template above
test_file_matches_template() {
    add; expect_status 0
    ( source "$CS/llamacpp-version-file.sh"
      render_version_file v0.6.0 123 2026-12-09 8080 d81235049384534c167caea52b85a694f6103d14 b11429 ) | diff -u - "$VF" || fail differs
}

# Tests that the port is copied from the nearest lower version file, here v0.5.0 rather than v1.1.1.
# Expected outcome: LLAMA_ARG_PORT is 8080 in the new file.
# Gherkin:
#   Scenario: The port comes from the nearest lower version
#     Given version files v0.5.0 with port 8080 and v1.1.1 with port 9000
#     When add-llamacpp-version.sh v0.6.0 123 runs
#     Then conf/llamacpp-v0.6.0.env sets LLAMA_ARG_PORT=8080
test_port_nearest_lower() { echo LLAMA_ARG_PORT=9000 > conf/llamacpp-v1.1.1.env; git add conf; git commit -qm f; add; expect_eq "$(key LLAMA_ARG_PORT)" 8080; }

# Tests that versions compare as numbers, so v0.10.0 is the lower version for v0.11.0.
# Expected outcome: LLAMA_ARG_PORT is 8080 in conf/llamacpp-v0.11.0.env.
# Gherkin:
#   Scenario: Versions compare as numbers
#     Given version files v0.9.0 with port 9000 and v0.10.0 with port 8080
#     When add-llamacpp-version.sh v0.11.0 123 runs
#     Then conf/llamacpp-v0.11.0.env sets LLAMA_ARG_PORT=8080
test_port_numeric_order() {
    echo LLAMA_ARG_PORT=9000 > conf/llamacpp-v0.9.0.env; echo LLAMA_ARG_PORT=8080 > conf/llamacpp-v0.10.0.env
    git add conf; git commit -qm f
    printf '4444444444444444444444444444444444444444\trefs/tags/v0.11.0\n4444444444444444444444444444444444444444\trefs/tags/b12000\n' >> "$STUB_TAGS_FILE"
    add v0.11.0; expect_status 0; grep -qx LLAMA_ARG_PORT=8080 conf/llamacpp-v0.11.0.env || fail port
}

# Tests that a release with no lower version file stops the script and writes no file.
# Expected outcome: exit status 1 and no file written.
# Gherkin:
#   Scenario: No lower version file stops the script
#     Given conf/ holds no llamacpp file with a version below v0.6.0
#     When add-llamacpp-version.sh v0.6.0 123 runs
#     Then it exits 1 and no file is written
test_no_lower_version() { git rm -q conf/llamacpp-v0.5.0.env; git commit -qm f; add; expect_failed; }

# Tests that a nearest lower version file without a port stops the script and writes no file.
# Expected outcome: exit status 1 and no file written.
# Gherkin:
#   Scenario: A lower version file without a port stops the script
#     Given the nearest lower version file has no LLAMA_ARG_PORT line
#     When add-llamacpp-version.sh v0.6.0 123 runs
#     Then it exits 1 and no file is written
test_lower_without_port() { sed -i '/^LLAMA_ARG_PORT=/d' conf/llamacpp-v0.5.0.env; git commit -qam f; add; expect_failed; }

# Tests that the new version is added to the llama-cpp list after the existing one.
# Expected outcome: the list is llamacpp-v0.5.0 then llamacpp-v0.6.0.
# Gherkin:
#   Scenario: The new version is listed in the manifest
#     Given the llama-cpp list holds only llamacpp-v0.5.0
#     When add-llamacpp-version.sh v0.6.0 123 succeeds
#     Then the llama-cpp list holds llamacpp-v0.5.0 then llamacpp-v0.6.0
test_listed() { add; expect_eq "$(listed)" 'llamacpp-v0.5.0 llamacpp-v0.6.0'; }

# Tests that the version file and the manifest land in one commit.
# Expected outcome: exactly one commit after the starting commit, changing the manifest and the version file.
# Gherkin:
#   Scenario: Both files are in one commit
#     Given the current branch has HEAD at commit C
#     When add-llamacpp-version.sh v0.6.0 123 succeeds
#     Then there is exactly one commit after C, changing the version file and the manifest
test_one_commit() {
    local c; c="$(git rev-parse HEAD)"; add
    expect_eq "$(git rev-list --count "$c"..HEAD)" 1
    expect_eq "$(git diff --name-only "$c" HEAD | paste -sd' ')" "build-conf/project-release.yaml $VF"
}

# Tests that the commit subject names the release tag.
# Expected outcome: the subject is "Add llama.cpp v0.6.0 support".
# Gherkin:
#   Scenario: The commit subject names the version
#     Given a repository with a clean manifest
#     When add-llamacpp-version.sh v0.6.0 123 succeeds
#     Then the commit subject is "Add llama.cpp v0.6.0 support"
test_commit_subject() { add; expect_eq "$(git log -1 --format=%s)" 'Add llama.cpp v0.6.0 support'; }

# Tests that the commit body names the issue.
# Expected outcome: the body is "Refs #123".
# Gherkin:
#   Scenario: The commit body names the issue
#     Given a repository with a clean manifest
#     When add-llamacpp-version.sh v0.6.0 123 succeeds
#     Then the commit body is "Refs #123"
test_commit_body() { add; expect_eq "$(git log -1 --format=%b)" 'Refs #123'; }

# Tests that a staged change outside the two files stays staged and out of the new commit.
# Expected outcome: README.md is still staged after the run and is not in the new commit.
# Gherkin:
#   Scenario: Unrelated staged changes stay out of the commit
#     Given README.md has a staged change
#     When add-llamacpp-version.sh v0.6.0 123 succeeds
#     Then README.md is still staged and is not in the new commit
test_unrelated_staged() {
    echo change >> README.md; git add README.md; add; expect_status 0
    expect_eq "$(git diff --cached --name-only)" README.md
}

# Tests that the version file path is the last line of standard output.
# Expected outcome: the last line of stdout is conf/llamacpp-v0.6.0.env.
# Gherkin:
#   Scenario: The version file path is the last line of stdout
#     Given a repository with a clean manifest
#     When add-llamacpp-version.sh v0.6.0 123 succeeds
#     Then the last line of stdout is conf/llamacpp-v0.6.0.env
test_prints_path() { add; expect_eq "$(tail -n1 "$LOG/out")" "$VF"; }

# Tests that a commit rejected by a pre-commit hook leaves the manifest and version file as they were.
# Expected outcome: exit status 1, the manifest unchanged, and no version file.
# Gherkin:
#   Scenario: A failed commit leaves no trace
#     Given a pre-commit hook that rejects every commit
#     When add-llamacpp-version.sh v0.6.0 123 runs
#     Then it exits 1, the manifest is unchanged and conf/llamacpp-v0.6.0.env does not exist
test_failed_commit() { printf '#!/bin/sh\nexit 1\n' > .git/hooks/pre-commit; chmod +x .git/hooks/pre-commit; add; expect_failed; }

# Tests that a failed manifest update leaves no trace.
# Expected outcome: exit status 1, the manifest unchanged, and no version file.
# Gherkin:
#   Scenario: A failed manifest update leaves no trace
#     Given release_manifest_tool.sh --add fails
#     When add-llamacpp-version.sh v0.6.0 123 runs
#     Then it exits 1, the manifest is unchanged and conf/llamacpp-v0.6.0.env does not exist
test_failed_manifest_update() {
    printf '#!/bin/sh\n[ "$1" = --list ] && exit 0\nexit 1\n' > scripts/release_manifest_tool.sh
    git commit -qam f; add; expect_failed
}

# Tests that an existing version file is never overwritten.
# Expected outcome: exit status 1 and the existing file's content is unchanged.
# Gherkin:
#   Scenario: An existing version file stops the script
#     Given conf/llamacpp-v0.6.0.env exists
#     When add-llamacpp-version.sh v0.6.0 123 runs
#     Then it exits 1 and that file is unchanged
test_existing_file() { echo keep > "$VF"; add; expect_status 1; expect_eq "$(cat "$VF")" keep; }

# Tests that a version already listed in the manifest stops the script and writes no file.
# Expected outcome: exit status 1 and no version file written.
# Gherkin:
#   Scenario: A version already in the manifest stops the script
#     Given the llama-cpp list already holds llamacpp-v0.6.0
#     When add-llamacpp-version.sh v0.6.0 123 runs
#     Then it exits 1 and no file is written
test_already_listed() { sed -i 's/- llamacpp-v0.5.0/&\n    - llamacpp-v0.6.0/' "$MANIFEST"; git commit -qam f; add; expect_status 1; expect_absent "$VF"; expect_stderr 'is already listed'; }

# Tests that uncommitted manifest changes stop the script, and that the script keeps the change and writes nothing.
# Expected outcome: exit status 1, the manifest holds only the uncommitted change, and no version file.
# Gherkin:
#   Scenario: Uncommitted manifest changes stop the script
#     Given build-conf/project-release.yaml has an uncommitted change
#     When add-llamacpp-version.sh v0.6.0 123 runs
#     Then it exits 1 and the manifest keeps that change only
test_dirty_manifest() {
    echo '# local' >> "$MANIFEST"; local before; before="$(cat "$MANIFEST")"
    add; expect_status 1; expect_eq "$(cat "$MANIFEST")" "$before"; expect_absent "$VF"
}

# Tests that the script acts on its own repository when run by its full path from another directory.
# Expected outcome: exit status 0 and the version file exists in the repository holding the script.
# Gherkin:
#   Scenario: A script run from another directory acts on its own repository
#     Given the current directory is outside the repository
#     When add-llamacpp-version.sh v0.6.0 123 runs by its full path
#     Then the repository holding the script gains the version file
test_other_directory() { cd "$FIXTURE"; add; expect_status 0; [ -f "$REPO/$VF" ] || fail missing; }

# Tests that a SIGTERM arriving after the manifest is updated leaves no trace.
# Expected outcome: a non-zero exit, the manifest unchanged and no version file.
# Gherkin:
#   Scenario: A run killed part-way leaves no trace
#     Given the script receives SIGTERM just after the manifest is updated
#     When add-llamacpp-version.sh v0.6.0 123 runs
#     Then the manifest is unchanged and conf/llamacpp-v0.6.0.env does not exist
test_killed_part_way() {
    mv scripts/release_manifest_tool.sh scripts/real_tool.sh
    printf '#!/bin/bash\nif [ "$1" = --add ]; then "$(dirname "$0")/real_tool.sh" "$@"; kill -TERM "$PPID"; else exec "$(dirname "$0")/real_tool.sh" "$@"; fi\n' > scripts/release_manifest_tool.sh
    chmod +x scripts/release_manifest_tool.sh
    git add scripts; git commit -qm f
    add; [ "$STATUS" -ne 0 ] || fail "exit 0"; expect_clean_failure
}

# Tests that a locked git index leaves no trace: the manifest is restored from HEAD and the version file is removed.
# Expected outcome: exit status 1, the manifest unchanged, and no version file.
# Gherkin:
#   Scenario: A locked index leaves no trace
#     Given .git/index.lock appears just after the manifest is updated
#     When add-llamacpp-version.sh v0.6.0 123 runs
#     Then it exits 1, the manifest is unchanged and conf/llamacpp-v0.6.0.env does not exist
test_locked_index() {
    mv scripts/release_manifest_tool.sh scripts/real_tool.sh
    printf '#!/bin/bash\nif [ "$1" = --add ]; then "$(dirname "$0")/real_tool.sh" "$@"; : > .git/index.lock; else exec "$(dirname "$0")/real_tool.sh" "$@"; fi\n' > scripts/release_manifest_tool.sh
    chmod +x scripts/release_manifest_tool.sh
    git add scripts; git commit -qm f
    add; expect_failed
}

# Tests that add-llamacpp-version.sh disables git's terminal prompts for every remote command.
# Expected outcome: exit status 0, and every ls-remote recorded by the git stub had GIT_TERMINAL_PROMPT=0.
# Gherkin:
#   Scenario: add-llamacpp-version.sh disables git prompts
#     Given a ready fixture
#     When add-llamacpp-version.sh runs successfully
#     Then every git command that contacts a remote receives GIT_TERMINAL_PROMPT=0
test_prompts_disabled() { add; expect_status 0; expect_prompts_disabled; }

# Tests that a failed git status check stops the script with exit status 1 and writes no file.
# Expected outcome: exit status 1, the manifest unchanged, and no version file.
# Gherkin:
#   Scenario: A failed manifest status check stops the version script
#     Given git status fails
#     When add-llamacpp-version.sh v0.6.0 123 runs
#     Then it exits 1 and no file is written
test_failed_status() { export STUB_GIT_FAIL=status; add; expect_failed; }

# Tests that a commit rejected while the index is locked reports which files may still be staged, by name.
# Expected outcome: stderr says the files may still be staged and names the version file and the manifest.
# Gherkin:
#   Scenario: An index that cannot be restored is reported
#     Given a commit hook that locks the index and rejects the commit
#     When add-llamacpp-version.sh v0.6.0 123 runs
#     Then stderr says the files may still be staged and names them
test_index_report() {
    printf '#!/bin/sh\n: > "$LOG/index-locked"\nexit 1\n' > .git/hooks/pre-commit; chmod +x .git/hooks/pre-commit
    add; expect_stderr 'may still be staged'; expect_stderr "$VF"; expect_stderr build-conf/project-release.yaml
}

# Tests that a manifest which cannot be restored from HEAD is not emptied.
# Expected outcome: the manifest is not empty after the run.
# Gherkin:
#   Scenario: A manifest that cannot be restored is not emptied
#     Given the commit is rejected and reading the manifest from HEAD fails
#     When add-llamacpp-version.sh v0.6.0 123 runs
#     Then the manifest is not empty
test_manifest_not_emptied() {
    export STUB_GIT_FAIL=show
    printf '#!/bin/sh\nexit 1\n' > .git/hooks/pre-commit; chmod +x .git/hooks/pre-commit
    add; [ -s "$MANIFEST" ] || fail "manifest is empty"
}

# Tests that a manifest which cannot be restored from HEAD is reported on stderr.
# Expected outcome: stderr says the manifest was not restored.
# Gherkin:
#   Scenario: A manifest that cannot be restored is reported
#     Given the commit is rejected and reading the manifest from HEAD fails
#     When add-llamacpp-version.sh v0.6.0 123 runs
#     Then stderr says the manifest was not restored
test_manifest_reported() {
    export STUB_GIT_FAIL=show
    printf '#!/bin/sh\nexit 1\n' > .git/hooks/pre-commit; chmod +x .git/hooks/pre-commit
    add; expect_stderr 'was not restored'
}

# Tests that add-llamacpp-version.sh works when called by a relative path with CDPATH set.
# Expected outcome: exit status 0.
# Gherkin:
#   Scenario: add-llamacpp-version.sh runs with CDPATH set
#     Given CDPATH is exported
#     When add-llamacpp-version.sh v0.6.0 123 runs by a relative path
#     Then it exits 0
test_cdpath() { export CDPATH="$FIXTURE"; cd "$FIXTURE" || fail cd; run repo/.cicd/scripts/add-llamacpp-version.sh v0.6.0 123; expect_status 0; }

# Tests that add-llamacpp-version.sh rejects a pull request number before writing a file.
# Expected outcome: exit status 1, and no version file written.
# Gherkin:
#   Scenario: The version script rejects a pull request number
#     Given number 46 is a pull request
#     When add-llamacpp-version.sh v0.6.0 46 runs
#     Then it exits 1 and no file is written
test_rejects_pull_request() { export STUB_ISSUE_KIND=pull; add v0.6.0 46; expect_failed; }

# Tests that add-llamacpp-version.sh stops when gh cannot read the issue number, and writes no file.
# Expected outcome: exit status 1, and no version file written.
# Gherkin:
#   Scenario: The version script stops when the number cannot be read
#     Given gh issue view fails for number 999
#     When add-llamacpp-version.sh v0.6.0 999 runs
#     Then it exits 1 and no file is written
test_number_unreadable() { export STUB_GH_ISSUE_FAIL=1; add v0.6.0 999; expect_failed; }

run_tests "$@"
