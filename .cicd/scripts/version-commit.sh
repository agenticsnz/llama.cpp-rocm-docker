# Commits or discards the two files of a llama.cpp version addition. Sourced, not run.

# Commits the version file and the manifest as one commit, leaving any other staged change out of it.
# The function stages the two paths, then commits only those paths, so unrelated work in the index is not swept in.
# The subject names the release tag and the body refers to the issue, as CONTRIBUTING.md requires.
# Parameters: $1 is the release tag, $2 the issue number, $3 the version file path, $4 the manifest path.
# Returns: status 1 when git add fails, otherwise the status of git commit; non-zero when the commit is rejected, for example by a hook.
commit_version_addition() {
    git add -- "$3" "$4" || return 1
    git commit -q -m "Add llama.cpp $1 support" -m "Refs #$2" -- "$3" "$4"
}

# Unstages the version file and the manifest, and reports on standard error by name when git cannot do it.
# The function runs git reset for both paths; when that fails, the paths may still be staged, and the message says so.
# It reports rather than stops, because it runs during failure cleanup and the caller decides what happens next.
# Parameters: $1 is the version file path, $2 is the manifest path.
# Returns: status 0 when git reset succeeded, status 1 after reporting the failure.
unstage_version_files() {
    if git reset -q -- "$1" "$2" > /dev/null 2>&1; then
        return 0
    fi
    printf 'Could not unstage %s and %s; they may still be staged.\n' "$1" "$2" >&2
    return 1
}

# Restores the manifest from HEAD through a temporary file, replacing the manifest only when the read succeeds.
# The function writes HEAD's copy beside the manifest, moves it into place only when the copy is non-empty, and removes the temporary file otherwise.
# On failure it reports on standard error that the manifest was not restored, and the manifest keeps its current content.
# Parameters: $1 is the manifest path.
# Returns: status 0 when the manifest was restored, status 1 after reporting the failure.
restore_manifest_from_head() {
    # The temporary file in the manifest's own directory, so the final move stays on one filesystem.
    local temp_path
    temp_path="$(dirname "$1")/.$(basename "$1").restore.$$"
    if git show "HEAD:$1" > "$temp_path" 2> /dev/null && [ -s "$temp_path" ]; then
        mv -f -- "$temp_path" "$1"
        return 0
    fi
    rm -f -- "$temp_path"
    printf 'The manifest %s was not restored from HEAD; it may still hold the uncommitted change.\n' "$1" >&2
    return 1
}

# Undoes a failed version addition as far as possible, and always returns 0 so the EXIT trap never changes the script's status.
# The function unstages both paths, restores the manifest from HEAD, and removes the version file only when HEAD does not contain it.
# Each step is attempted whatever the earlier steps did, because the EXIT trap runs after a failure of any step.
# Parameters: $1 is the version file path, $2 is the manifest path.
# Returns: status 0 always; failures of the steps are reported on standard error by the helpers.
discard_version_addition() {
    unstage_version_files "$1" "$2" || true
    restore_manifest_from_head "$2" || true
    git cat-file -e "HEAD:$1" 2> /dev/null || rm -f -- "$1"
    return 0
}
