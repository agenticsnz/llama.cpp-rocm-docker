# Branch name parts for issue branches. Sourced, not run.

# Reads issue labels from standard input and prints the one label that names the branch kind.
# The function keeps only the four accepted labels, so every other label an issue carries is ignored.
# It counts the accepted labels as they are read and prints the label only when exactly one was seen.
# Parameters: none; the labels arrive on standard input, one per line.
# Returns: status 0 with the label on standard output when exactly one accepted label is present, status 1 otherwise.
select_branch_label() {
    # The number of accepted labels read so far.
    local accepted_count=0
    # The most recent accepted label, printed when the count ends at one.
    local selected_label=""
    # The label line currently read from standard input.
    local label_line=""
    while IFS= read -r label_line || [ -n "$label_line" ]; do
        accepted_label_seen "$label_line" && { accepted_count=$((accepted_count + 1)); selected_label="$label_line"; }
    done
    [ "$accepted_count" -eq 1 ] || return 1
    printf '%s\n' "$selected_label"
}

# Tests whether a label is one of the four labels that name an issue branch.
# The function matches the label exactly against the accepted list, so similar names do not count.
# It performs no output and has no side effects.
# Parameters: $1 is the label to test.
# Returns: status 0 when the label is one of bug, enhancement, infrastructure or add-targets, status 1 otherwise.
accepted_label_seen() {
    case "$1" in
        bug|enhancement|infrastructure|add-targets) return 0 ;;
        *) return 1 ;;
    esac
}

# Converts one word into a kebab-case fragment made only of lowercase letters, digits and hyphens.
# The function lowercases the word in the C locale, turns each run of other characters into one hyphen, and trims hyphens at both ends.
# It performs no file access and prints nothing when no usable character remains.
# Parameters: $1 is the word to convert.
# Prints: the converted word on one line, possibly empty.
kebab_word() {
    printf '%s\n' "$1" \
        | LC_ALL=C tr '[:upper:]' '[:lower:]' \
        | LC_ALL=C sed -E -e 's/[^a-z0-9]+/-/g' -e 's/^-//' -e 's/-$//'
}

# Turns an issue title into a branch description of at most five kebab-case words.
# The function splits the title on whitespace without glob expansion, converts each word, drops empty results, and keeps the first five.
# It fails when fewer than three usable words remain, so a title too short to describe the work stops the run.
# Parameters: $1 is the issue title.
# Prints: the joined words separated by hyphens on one line.
# Returns: status 0 with the description on standard output, status 1 when fewer than three words remain.
describe_issue_title() {
    # The converted words, one per line, empty words removed and capped at five.
    local title_words=""
    # The number of usable words in title_words.
    local word_count=0
    title_words="$(printf '%s' "$1" | LC_ALL=C tr -s '[:space:]' '\n' \
        | while IFS= read -r title_word || [ -n "$title_word" ]; do kebab_word "$title_word"; done \
        | grep -v '^$' | head -n 5 || true)"
    word_count="$(printf '%s' "$title_words" | grep -c . || true)"
    [ "$word_count" -ge 3 ] || return 1
    printf '%s\n' "$title_words" | paste -sd- -
}
