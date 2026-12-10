# Reads an issue's title and labels with the GitHub CLI. Sourced, not run.

# Prints the title of a GitHub issue on standard output.
# The function asks gh for the title field only, so no other issue data is read or printed.
# It performs one read-only request and never modifies the issue.
# Parameters: $1 is the issue number, digits only.
# Returns: the status of gh, which is non-zero when the issue cannot be read.
read_issue_title() {
    gh issue view "$1" --json title --jq .title
}

# Stops the run unless a number names an issue, rejecting a pull request or a number gh cannot read.
# GitHub numbers issues and pull requests from one sequence, so the function asks gh for the number's URL and accepts only an /issues/ path with that number.
# A URL for a pull request is reported as one; any other answer, including a failed gh call, is reported as a number that could not be read.
# Parameters: $1 is the number, digits only, already checked by is_issue_number.
# Returns: status 0 when the number is an issue; otherwise exits 1 with the reason on standard error, through check_failed.
require_issue_number() {
    # The URL gh reports for the number, empty when gh gave no answer.
    local issue_url=""
    issue_url="$(gh issue view "$1" --json url --jq .url)" \
        || check_failed "Number $1 could not be read as an issue."
    case "$issue_url" in
        */issues/"$1") return 0 ;;
        */pull/"$1") check_failed "Number $1 is a pull request, not an issue." ;;
        *) check_failed "Number $1 could not be read as an issue." ;;
    esac
}

# Prints the label names of a GitHub issue, one per line, on standard output.
# The function asks gh for the label names only, so the output can be piped into label selection.
# It performs one read-only request and never modifies the issue.
# Parameters: $1 is the issue number, digits only.
# Returns: the status of gh, which is non-zero when the issue cannot be read.
read_issue_labels() {
    gh issue view "$1" --json labels --jq '.labels[].name'
}
