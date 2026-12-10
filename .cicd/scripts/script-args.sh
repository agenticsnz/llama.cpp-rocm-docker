# Argument and failure helpers shared by the CI/CD entry scripts. Sourced, not run.

# Prints a usage error and its usage line to standard error, then exits with status 2.
# The function is called by an entry script when its arguments are wrong, before it touches anything.
# It writes the message on one line and the usage text on the next, both to standard error.
# Parameters: $1 is the message describing the wrong argument; $2 is the usage text to show.
# Exits: always, with status 2.
usage_error() {
    printf '%s\n' "$1" >&2
    printf 'Usage: %s\n' "$2" >&2
    exit 2
}

# Prints a failed check to standard error, then exits with status 1.
# The function is called when a value cannot be determined or verified, so the run stops without guessing.
# It writes the message as one line to standard error and does not modify any file.
# Parameters: $1 is the message naming the failed check.
# Exits: always, with status 1.
check_failed() {
    printf '%s\n' "$1" >&2
    exit 1
}

# Tests whether a string is a plain issue number made only of decimal digits.
# The function matches the whole string against a digits-only pattern, so no shell syntax or spaces pass.
# It performs no output and no side effects, and an empty string is rejected.
# Parameters: $1 is the string to test.
# Returns: status 0 when $1 is one or more digits, status 1 otherwise.
is_issue_number() {
    [[ "$1" =~ ^[0-9]+$ ]]
}
