# Lists release combinations on standard error under a heading. Sourced, not run.

# Writes one line per combination to standard error, each beginning with the heading and a colon.
# The function loops over the combinations given after the heading and prints each one as "<heading>: <combination>".
# It keeps the report on standard error so the listing on standard output stays clean for the caller.
# Parameters: $1 is the heading, such as Pushed or Build failed; $2 onwards are the combinations to list.
# Returns: status 0 after every combination has been written; with no combinations it writes nothing.
report_images() {
    # Heading that begins every line of this report.
    local heading="$1"
    shift
    # Combination written on the current line of the report.
    local combination
    for combination in "$@"; do
        printf '%s: %s\n' "$heading" "$combination" >&2
    done
}
