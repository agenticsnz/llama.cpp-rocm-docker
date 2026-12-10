#!/usr/bin/env bash
# Creates the issue branch from the base branch as origin has it, and switches to it.
# Usage: create-issue-branch.sh <issue-number> <base-branch>
# It prints the new branch name as the last line of standard output and creates no commit and pushes nothing.
set -euo pipefail

# Stops git from prompting on the terminal, because no script in this flow may prompt.
export GIT_TERMINAL_PROMPT=0

# A relative call with CDPATH set would make cd print a second directory and break the lookup below.
unset CDPATH

# The directory holding this script, found from its own path so the repository it acts on is fixed.
SCRIPTS_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
cd "$SCRIPTS_DIR/../.."

# shellcheck source=/dev/null
source "$SCRIPTS_DIR/script-args.sh"
# shellcheck source=/dev/null
source "$SCRIPTS_DIR/issue-lookup.sh"
# shellcheck source=/dev/null
source "$SCRIPTS_DIR/branch-naming.sh"

# The usage line shown with every argument error.
USAGE='create-issue-branch.sh <issue-number> <base-branch>'

# Check the arguments before anything is read or changed.
[ "$#" -eq 2 ] || usage_error "Expected exactly two arguments." "$USAGE"
ISSUE_NUMBER="$1"
BASE_BRANCH="$2"
is_issue_number "$ISSUE_NUMBER" || usage_error "The issue number must be digits only." "$USAGE"
# A pull request number is refused before any label, title or branch is read or created.
require_issue_number "$ISSUE_NUMBER"

# The issue's labels, read from GitHub, from which exactly one accepted label must be chosen.
ISSUE_LABELS="$(read_issue_labels "$ISSUE_NUMBER")" || check_failed "Issue $ISSUE_NUMBER could not be read."
LABEL="$(printf '%s\n' "$ISSUE_LABELS" | select_branch_label)" \
    || check_failed "Issue $ISSUE_NUMBER needs exactly one of bug, enhancement, infrastructure or add-targets."

# The issue's title, read from GitHub, and its short kebab-case description.
ISSUE_TITLE="$(read_issue_title "$ISSUE_NUMBER")" || check_failed "Issue $ISSUE_NUMBER title could not be read."
DESCRIPTION="$(describe_issue_title "$ISSUE_TITLE")" || check_failed "Issue $ISSUE_NUMBER title has fewer than three words."
BRANCH_NAME="$LABEL/issue-$ISSUE_NUMBER-$DESCRIPTION"

# Fetch the base branch from origin, so the new branch starts from what origin has, not from the local copy.
git fetch -q origin "+refs/heads/$BASE_BRANCH:refs/remotes/origin/$BASE_BRANCH" \
    || check_failed "Base branch $BASE_BRANCH could not be fetched from origin; it may be missing, or the network or credentials may be at fault."

# Refuse a branch name already in use locally.
if git show-ref --verify --quiet "refs/heads/$BRANCH_NAME"; then
    check_failed "Branch $BRANCH_NAME already exists locally."
fi

# Refuse a branch name already on origin; exit status 2 from ls-remote means no such branch.
ORIGIN_STATUS=0
git ls-remote --exit-code --heads origin "refs/heads/$BRANCH_NAME" > /dev/null || ORIGIN_STATUS=$?
case "$ORIGIN_STATUS" in
    0) check_failed "Branch $BRANCH_NAME already exists on origin." ;;
    2) ;;
    *) check_failed "origin could not be queried for $BRANCH_NAME." ;;
esac

# Create the branch at origin's base and switch to it, without tracking, so nothing is pushed.
git switch -q --no-track -c "$BRANCH_NAME" "origin/$BASE_BRANCH" \
    || check_failed "Branch $BRANCH_NAME could not be created from origin/$BASE_BRANCH."
printf '%s\n' "$BRANCH_NAME"
