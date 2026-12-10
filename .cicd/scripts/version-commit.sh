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

# Restores the manifest from HEAD and removes the version file, so a failed run leaves no trace even when the index is unusable.
# The function first tries to unstage both paths, ignoring a failure because the restore below does not depend on the index.
# It restores the manifest by reading HEAD from the object store, and removes the version file only when HEAD does not contain it.
# It is run from an EXIT trap, so it always returns 0 and never changes the exit status of the script that called it.
# Parameters: $1 is the version file path, $2 is the manifest path.
# Returns: status 0 always.
discard_version_addition() {
    git reset -q -- "$1" "$2" > /dev/null 2>&1 || true
    if git cat-file -e "HEAD:$2" 2> /dev/null; then
        git show "HEAD:$2" > "$2" 2> /dev/null || true
    fi
    git cat-file -e "HEAD:$1" 2> /dev/null || rm -f -- "$1"
    return 0
}
