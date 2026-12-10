# Resolves the hook script paths and calls the matrix hook and the push script. Sourced, not run.

# Prints the path of a hook script, using the default when the value is empty, and makes the path absolute.
# The function chooses between the configured value and the default, then prefixes a relative path with the current directory.
# An absolute path is printed unchanged, so an override outside the repository keeps working.
# Parameters: $1 is the configured value, which may be empty; $2 is the default path used when the value is empty.
# Returns: status 0 with the absolute path on standard output.
resolve_hook_path() {
    # Path the caller configured, or empty when the default should be used.
    local value="$1"
    # Path used when the configured value is empty.
    local default="$2"
    # Chosen path before it is made absolute.
    local path
    if [ -z "$value" ]; then
        path="$default"
    else
        path="$value"
    fi
    case "$path" in
        /*) printf '%s\n' "$path" ;;
        *) printf '%s/%s\n' "$PWD" "$path" ;;
    esac
}

# Calls the matrix hook for one combination and reports the answer as status 0, 3 or 1.
# The function runs the hook with the three values, sends the hook's stdout to stderr and captures its stderr as the reason.
# Status 0 passes any warning on, status 3 reports the skip only when verbose is yes, and any other status is a failed check.
# Parameters: $1 is the hook script path; $2 is verbose, yes or no; $3, $4 and $5 are the llama.cpp, ROCm and architecture values.
# Returns: status 0 when compatible; status 3 when incompatible; status 1 when the hook failed, with its status and reason on standard error.
check_matrix() {
    # Hook script to call for this combination.
    local script="$1"
    # Whether to explain a skip, yes or no.
    local verbose="$2"
    # Llama.cpp value of the combination.
    local llamacpp="$3"
    # ROCm value of the combination.
    local rocm="$4"
    # Architecture value of the combination.
    local arch="$5"
    # Combination as the words shown in messages.
    local combination="$llamacpp $rocm $arch"
    # Hook stderr, captured as the reason for the answer.
    local reason
    # Exit status of the hook, zero when it was not run or succeeded.
    local status=0
    # Stdout of the hook goes to fd 1, which is sent to standard error by 1>&3 with fd 3 pointing at standard error.
    { reason="$("$script" --llamacpp "$llamacpp" --rocm "$rocm" --arch "$arch" 2>&1 1>&3 < /dev/null)" || status=$?; } 3>&2
    case "$status" in
        0)
            if [ -n "$reason" ]; then printf '%s\n' "$reason" >&2; fi
            return 0
            ;;
        3)
            if [ "$verbose" = yes ]; then echo "Skipped $combination: incompatible. $reason" >&2; fi
            return 3
            ;;
        *)
            echo "Matrix check failed for $combination with status $status." >&2
            if [ -n "$reason" ]; then printf '%s\n' "$reason" >&2; fi
            return 1
            ;;
    esac
}

# Calls the push script with the check and overwrite flags followed by the image tags, and returns its status.
# The function builds the flag list from the two settings, then runs the script with no standard input and standard output sent to standard error.
# The script's standard output therefore cannot mix into the dry run listing, and the script cannot consume the caller's input.
# Parameters: $1 is the push script path; $2 is check, yes or no; $3 is overwrite, yes or no; $4 onwards are the image tags.
# Returns: the exit status of the push script.
run_push_script() {
    # Push script to call.
    local script="$1"
    # Whether the script is asked to check the tags only, yes or no.
    local check="$2"
    # Whether the script may overwrite existing tags, yes or no.
    local overwrite="$3"
    shift 3
    # Flags passed to the script before the tags, built from the two settings.
    local -a flags=()
    if [ "$check" = yes ]; then flags+=(--check); fi
    if [ "$overwrite" = yes ]; then flags+=(--overwrite-existing); fi
    "$script" "${flags[@]}" "$@" < /dev/null 1>&2
}
