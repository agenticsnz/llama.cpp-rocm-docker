# Reads an issue's title and labels with the GitHub CLI. Sourced, not run.

# Prints the title of a GitHub issue on standard output.
# The function asks gh for the title field only, so no other issue data is read or printed.
# It performs one read-only request and never modifies the issue.
# Parameters: $1 is the issue number, digits only.
# Returns: the status of gh, which is non-zero when the issue cannot be read.
read_issue_title() {
    gh issue view "$1" --json title --jq .title
}

# Prints the label names of a GitHub issue, one per line, on standard output.
# The function asks gh for the label names only, so the output can be piped into label selection.
# It performs one read-only request and never modifies the issue.
# Parameters: $1 is the issue number, digits only.
# Returns: the status of gh, which is non-zero when the issue cannot be read.
read_issue_labels() {
    gh issue view "$1" --json labels --jq '.labels[].name'
}
