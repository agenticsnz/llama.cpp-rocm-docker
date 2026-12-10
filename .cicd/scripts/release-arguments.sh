# Reads the release build command line and stores each pin and switch in a variable. Sourced, not run.

# Stores a pin value in the named variable, refusing an empty value, a value starting with a dash, or a variable that is already set.
# The function looks up the variable by name, and it refuses an empty value or one starting with a dash, so a missing value is never taken from the next flag.
# It stores the value with printf -v, so the caller's variable receives the value and no other variable changes.
# Parameters: $1 is the name of the pin variable; $2 is the flag, used in the message; $3 is the value given after the flag.
# Returns: status 0 when the value is stored; status 2 with a message on standard error when the value is empty, starts with a dash or the pin was already set.
apply_pin() {
    # Name of the pin variable to store into, looked up through indirection.
    local pin_name="$1"
    # Flag text and value given on the command line for this pin.
    local flag="$2" value="$3"
    if [ -z "$value" ] || [[ "$value" == -* ]]; then
        echo "$flag needs a value." >&2
        return 2
    fi
    if [ -n "${!pin_name}" ]; then
        echo "$flag was given more than once." >&2
        return 2
    fi
    printf -v "$pin_name" '%s' "$value"
}

# Reads every argument of the release command line into the global pin and switch variables.
# The function first resets every variable to its default, then walks the arguments one at a time and sets the matching variable.
# It rejects unknown arguments, a pin without a value, a repeated pin and --overwrite-existing without --push, each with status 2.
# Parameters: $@ is the command line as given to the release script. Returns: status 0 when every argument is valid; status 2 with a message on standard error otherwise.
apply_release_arguments() {
    # Resets the pin variables so that a previous call cannot leak a value into this one.
    PIN_LLAMACPP='' PIN_ROCM='' PIN_ARCH=''
    # Resets the switches to no, which is the default when a flag is absent.
    PUSH=no OVERWRITE_EXISTING=no DRY_RUN=no VERBOSE=no SHOW_HELP=no
    while [ "$#" -gt 0 ]; do
        case "$1" in
            --pin-llamacpp) apply_pin PIN_LLAMACPP "$1" "${2-}" || return 2; shift 2 ;;
            --pin-rocm) apply_pin PIN_ROCM "$1" "${2-}" || return 2; shift 2 ;;
            --pin-arch) apply_pin PIN_ARCH "$1" "${2-}" || return 2; shift 2 ;;
            --push) PUSH=yes; shift ;;
            --overwrite-existing) OVERWRITE_EXISTING=yes; shift ;;
            --dry-run) DRY_RUN=yes; shift ;;
            --verbose) VERBOSE=yes; shift ;;
            -h|--help) SHOW_HELP=yes; shift ;;
            *) echo "Unknown argument: $1" >&2; return 2 ;;
        esac
    done
    # Overwriting is only meaningful when pushing, so the combination is refused before any work starts.
    if [ "$OVERWRITE_EXISTING" = yes ] && [ "$PUSH" = no ]; then
        echo "--overwrite-existing needs --push." >&2
        return 2
    fi
}
