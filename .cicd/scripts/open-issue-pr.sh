#!/usr/bin/env bash
# Pushes the current branch to origin and opens a pull request from it into the base branch.
# Usage: open-issue-pr.sh <issue-number> <base-branch>
# The title is the issue's title and the body is "Refs #<issue-number>"; both reach gh as data and are never evaluated.
# It prints the pull request URL as the last line of standard output, and it stops before pushing when there is nothing sensible to open.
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

# The usage line shown with every argument error.
USAGE='open-issue-pr.sh <issue-number> <base-branch>'

# Check the arguments before anything is read or pushed.
[ "$#" -eq 2 ] || usage_error "Expected an issue number and a base branch." "$USAGE"
ISSUE_NUMBER="$1"
BASE_BRANCH="$2"
is_issue_number "$ISSUE_NUMBER" || usage_error "The issue number must be digits only." "$USAGE"
# A pull request number is refused before the branch is checked or anything is pushed.
require_issue_number "$ISSUE_NUMBER"

# The branch checked out now; a detached HEAD has no branch name and stops the run.
BRANCH="$(git symbolic-ref --quiet --short HEAD)" || check_failed "No branch is checked out; nothing is pushed."
[ "$BRANCH" != "$BASE_BRANCH" ] || check_failed "The current branch is $BASE_BRANCH, the base branch; nothing is pushed."
# Refuse main outright, so no pull request is ever opened from it and no push can reach it.
[ "$BRANCH" != main ] || check_failed "The current branch is main; nothing is pushed."

# Fetch the base branch from origin, so the commit count below compares against what origin has.
git fetch -q origin "+refs/heads/$BASE_BRANCH:refs/remotes/origin/$BASE_BRANCH" \
    || check_failed "Base branch $BASE_BRANCH could not be fetched from origin; it may be missing, or the network or credentials may be at fault."

# Require at least one commit beyond the base branch on origin, so an empty pull request is never opened.
COMMITS_AHEAD="$(git rev-list --count "origin/$BASE_BRANCH..HEAD")" \
    || check_failed "The commits beyond origin/$BASE_BRANCH could not be counted; nothing is pushed."
[ "$COMMITS_AHEAD" -gt 0 ] || check_failed "$BRANCH has no commits beyond origin/$BASE_BRANCH; nothing is pushed."

# The issue's title, which becomes the pull request title.
ISSUE_TITLE="$(read_issue_title "$ISSUE_NUMBER")" || check_failed "Issue $ISSUE_NUMBER could not be read; nothing is pushed."

# Push the branch; a rejected push stops the run before any pull request is opened.
# Push by an explicit refspec naming the same branch at both ends, so push.default and remote push mappings cannot send it to main.
git push -q -u origin "refs/heads/$BRANCH:refs/heads/$BRANCH" || check_failed "The push of $BRANCH was rejected."

# Open the pull request from the pushed branch, and print its URL as the result.
PR_URL="$(gh pr create --base "$BASE_BRANCH" --head "$BRANCH" --title "$ISSUE_TITLE" --body "Refs #$ISSUE_NUMBER")" \
    || check_failed "gh pr create failed; $BRANCH stays pushed."
printf '%s\n' "$PR_URL"
