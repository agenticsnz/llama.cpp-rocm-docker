# Calls build-rocm.sh for one combination, resolves its image tags and finds tags shared between images. Sourced, not run.

# Runs build-rocm.sh for one combination with the four configuration files and any extra flags.
# The function splits the combination into its three values, names the matching files under conf/, and adds the shared build configuration.
# It runs from the current directory with standard input closed, so the build cannot consume input meant for the release run.
# Parameters: $1 is the combination as "<llama.cpp> <ROCm> <architecture>"; $2 onwards are extra flags passed to build-rocm.sh.
# Returns: the exit status of build-rocm.sh; its output is left on the caller's standard output and standard error.
run_build_rocm() {
    # Combination string passed by the caller, split into its three values below.
    local combination="$1"
    shift
    # Llama.cpp value of the combination, which names conf/<value>.env.
    local llamacpp
    # ROCm value of the combination, which names conf/<value>.env.
    local rocm
    # Architecture value of the combination, which names conf/<value>.env.
    local arch
    read -r llamacpp rocm arch <<< "$combination"
    scripts/build-rocm.sh --llamacpp-env "conf/$llamacpp.env" --rocm-env "conf/$rocm.env" --arch-env "conf/$arch.env" --config-env conf/build-config.env "$@" < /dev/null
}

# Prints the image tags that build-rocm.sh reports for one combination in a dry run, separated by single spaces.
# The function runs the dry run, keeps the value of each --tag line, and joins the values onto one line.
# It fails when the dry run fails, when it prints no tag, or when a --tag line is not exactly a flag and one reference, because an image without a usable tag cannot be pushed or checked.
# Parameters: $1 is the combination as "<llama.cpp> <ROCm> <architecture>".
# Returns: status 0 with the tags on standard output; status 1 when the dry run fails or prints no tag.
resolve_image_tags() {
    # Combination passed to the dry run.
    local combination="$1"
    # Full output of the dry run, which holds the --tag lines.
    local output
    # Value of each --tag line, one per line, taken before the tags are joined.
    local tag_lines
    # Tags taken from the --tag lines, joined with spaces.
    local tags
    if ! output="$(run_build_rocm "$combination" --dry-run)"; then
        return 1
    fi
    # Awk fails when a --tag line is not exactly a flag and one reference, such as a reference split by a space.
    if ! tag_lines="$(printf '%s\n' "$output" | awk '$1 == "--tag" { if (NF == 2) print $2; else malformed = 1 } END { exit malformed }')"; then
        return 1
    fi
    tags="$(printf '%s\n' "$tag_lines" | paste -sd' ' -)"
    if [ -z "$tags" ]; then
        return 1
    fi
    printf '%s\n' "$tags"
}

# Prints the first tag that appears more than once in the tags read from standard input.
# The function records each tag as it reads it, and stops at the first line whose tag was already recorded.
# It prints nothing and fails when every tag is different, so the caller can treat that as no shared tag.
# Parameters: none; the tags are read from standard input, one per line.
# Returns: status 0 with the repeated tag on standard output; status 1 when no tag repeats.
find_shared_tag() {
    awk 'seen[$0]++ { print; found = 1; exit } END { exit !found }'
}

# Writes the state of the push phase to standard error: the images pushed, the pushes that failed and the images not yet confirmed.
# The function reports the three lists under their headings, so a run that is interrupted during the pushes still shows where every image stands.
# It reads the arrays PUSHED, PUSH_FAILURES and NOT_CONFIRMED set by the entry script, and writes nothing for an empty list.
# Parameters: none. Returns: status 0 after the three reports have been written.
report_push_progress() {
    report_images "Pushed" "${PUSHED[@]}"
    report_images "Push failed" "${PUSH_FAILURES[@]}"
    report_images "Not confirmed" "${NOT_CONFIRMED[@]}"
}
