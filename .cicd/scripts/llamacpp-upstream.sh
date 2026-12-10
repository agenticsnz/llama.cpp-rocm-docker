# Upstream llama.cpp tag lookups and the web UI bundle check. Sourced, not run.

# The upstream llama.cpp repository, queried with git ls-remote; llama.cpp is never cloned.
UPSTREAM_URL=https://github.com/ggml-org/llama.cpp.git

# Tests whether a string has the form of a release tag, vX.Y.Z with decimal numbers only.
# The function matches the whole string against that form, so a path or a shell fragment is rejected.
# It performs no output and no network access.
# Parameters: $1 is the string to test.
# Returns: status 0 when $1 has the form vX.Y.Z, status 1 otherwise.
is_release_tag() {
    [[ "$1" =~ ^v[0-9]+\.[0-9]+\.[0-9]+$ ]]
}

# Prints the commit a release tag points to, preferring the peeled line for an annotated tag.
# The function queries upstream for the tag and its peeled form, then prefers the ^{} line because an annotated tag names its commit there.
# It fails when the query fails or upstream has no such tag, so the caller stops rather than guessing.
# Parameters: $1 is the release tag, already checked with is_release_tag.
# Prints: the 40-character commit SHA on one line.
# Returns: status 0 with the SHA on standard output, status 1 when the query fails or the tag is unknown.
resolve_release_commit() {
    # The raw ls-remote output for the tag and its peeled form.
    local tags_output=""
    tags_output="$(git ls-remote --tags "$UPSTREAM_URL" "refs/tags/$1" "refs/tags/$1^{}")" || return 1
    printf '%s\n' "$tags_output" | awk -v peeled="refs/tags/$1^{}" -v plain="refs/tags/$1" '
        $2 == peeled { peeled_sha = $1 }
        $2 == plain { plain_sha = $1 }
        END {
            if (peeled_sha != "") { print peeled_sha; exit 0 }
            if (plain_sha != "") { print plain_sha; exit 0 }
            exit 1
        }'
}

# Prints the highest bNNNN build tag that names a commit, counting the number as an integer.
# The function lists every upstream tag, keeps the bNNNN lines whose commit is the given SHA (plain or peeled), and keeps the largest number.
# It fails when the query fails or no build tag names the commit, so a release commit with no build tag stops the run.
# Parameters: $1 is the 40-character commit SHA.
# Prints: the build tag such as b11429 on one line.
# Returns: status 0 with the tag on standard output, status 1 when the query fails or no build tag names the commit.
find_build_tag() {
    # The raw ls-remote output for every tag upstream publishes.
    local tags_output=""
    tags_output="$(git ls-remote --tags "$UPSTREAM_URL")" || return 1
    printf '%s\n' "$tags_output" | awk -v sha="$1" '
        $1 == sha && $2 ~ /^refs\/tags\/b[0-9]+(\^\{\})?$/ {
            name = $2
            sub(/^refs\/tags\//, "", name)
            sub(/\^\{\}$/, "", name)
            number = substr(name, 2) + 0
            if (number > best) { best = number; best_name = name }
        }
        END {
            if (best_name == "") exit 1
            print best_name
        }'
}

# Checks whether the web UI bundle for a build tag is published, without following the redirect.
# The function requests the bundle checksum URL once and compares the HTTP status with 302, which is the answer for a published bundle.
# A 302 is accepted as published because the redirect target is not followed; any other status, or no response within 30 seconds, fails.
# Parameters: $1 is the build tag such as b11429.
# Returns: status 0 when the answer is 302, status 1 otherwise.
ui_bundle_resolves() {
    # The HTTP status returned for the bundle checksum URL, or 000 when there was no response.
    local http_status=""
    http_status="$(curl -s -o /dev/null -w '%{http_code}' --max-time 30 \
        "https://huggingface.co/buckets/ggml-org/llama-ui/resolve/$1/dist.tar.gz.sha256" || true)"
    [ "$http_status" = 302 ]
}
