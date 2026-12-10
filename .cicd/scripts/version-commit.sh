# Commits or discards the two files of a llama.cpp version addition. Sourced, not run.

# Commits the version file and the manifest as one commit, leaving any other staged change out of it.
# The function stages the two paths, then commits only those paths, so unrelated work in the index is not swept in.
# The subject names the release tag and the body refers to the issue, as CONTRIBUTING.md requires.
# Parameters: $1 is the release tag, $2 the issue number, $3 the version file path, $4 the manifest path.
# Returns: the status of git commit; non-zero when the commit is rejected, for example by a hook.
commit_version_addition() {
    git add -- "$3" "$4"
    git commit -q -m "Add llama.cpp $1 support" -m "Refs #$2" -- "$3" "$4"
}

# Removes the version file and restores the manifest so that a failed run leaves the working tree as it was.
# The function unstages both paths, restores the manifest from the index, and removes the version file only while it is uncommitted.
# It is run from an EXIT trap, so it also runs on signals, and it never touches any other path.
# Parameters: $1 is the version file path, $2 is the manifest path.
# Returns: the status of the last git command; the caller ignores it because it runs during failure cleanup.
discard_version_addition() {
    git reset -q -- "$1" "$2"
    git checkout -q -- "$2"
    git clean -fq -- "$1"   # removes the file only while it is uncommitted
}
