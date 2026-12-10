#!/usr/bin/env bash
# Adds one llama.cpp release to the current branch: writes its version file, lists it in the manifest and commits both.
# Usage: add-llamacpp-version.sh <release-tag> <issue-number>
# It prints the version file path as the last line of standard output, and either makes one commit or leaves the working tree as it was.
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
source "$SCRIPTS_DIR/llamacpp-upstream.sh"
# shellcheck source=/dev/null
source "$SCRIPTS_DIR/llamacpp-version-file.sh"
# shellcheck source=/dev/null
source "$SCRIPTS_DIR/version-commit.sh"
# shellcheck source=/dev/null
source "$SCRIPTS_DIR/issue-lookup.sh"

# The usage line shown with every argument error.
USAGE='add-llamacpp-version.sh <release-tag> <issue-number>'

# Check the arguments before anything is queried or changed.
[ "$#" -eq 2 ] || usage_error "Expected a release tag and an issue number." "$USAGE"
TAG="$1"
ISSUE_NUMBER="$2"
is_release_tag "$TAG" || usage_error "The release tag must have the form vX.Y.Z." "$USAGE"
is_issue_number "$ISSUE_NUMBER" || usage_error "The issue number must be digits only." "$USAGE"
# A pull request number is refused before any file is checked, queried or written.
require_issue_number "$ISSUE_NUMBER"

# The manifest changed by the release_manifest_tool and the version file this run writes.
MANIFEST=build-conf/project-release.yaml
VERSION_FILE="conf/llamacpp-$TAG.env"
# The conf directory by absolute path, so the version lookup does not depend on the working directory.
CONF_DIR="$PWD/conf"

# Refuse to overwrite a version file that already exists.
[ ! -e "$VERSION_FILE" ] || check_failed "$VERSION_FILE already exists."

# The manifest's uncommitted status; a failed status check is not the same thing as a clean manifest.
MANIFEST_STATUS="$(git status --porcelain -- "$MANIFEST")" || check_failed "The status of $MANIFEST could not be read."
# Refuse a manifest with uncommitted changes, which the commit would otherwise sweep up.
[ -z "$MANIFEST_STATUS" ] || check_failed "$MANIFEST has uncommitted changes."

# The versions the manifest already lists for llama.cpp, read before anything is added.
LISTED_VERSIONS="$("$PWD/scripts/release_manifest_tool.sh" --list llama-cpp)" \
    || check_failed "The llama-cpp list in $MANIFEST could not be read."
printf '%s\n' "$LISTED_VERSIONS" | grep -qx "llamacpp-$TAG" \
    && check_failed "llamacpp-$TAG is already listed in $MANIFEST."

# The version file to take the port from, and the port it sets.
PREVIOUS_FILE="$(find_previous_version "$CONF_DIR" "$TAG")" \
    || check_failed "No llama.cpp version file below $TAG to take the port from."
PORT="$(read_port "$PREVIOUS_FILE")" || check_failed "$PREVIOUS_FILE has no LLAMA_ARG_PORT line."

# The commit of the release, and the bNNNN build tag on that commit.
COMMIT_SHA="$(resolve_release_commit "$TAG")" \
    || check_failed "Release $TAG is not a tag upstream, or the upstream query failed."
BUILD_TAG="$(find_build_tag "$COMMIT_SHA")" \
    || check_failed "No bNNNN build tag names the commit of $TAG."

# The web UI bundle for that build tag, checked without following the redirect.
ui_bundle_resolves "$BUILD_TAG" \
    || check_failed "Web UI bundle $BUILD_TAG did not answer 302 for its checksum URL."

# Any exit before the commit completes removes the version file and restores the manifest.
trap 'discard_version_addition "$VERSION_FILE" "$MANIFEST"' EXIT
trap 'exit 1' INT TERM

# The UTC date of this run, written into the version file's Created line.
RUN_DATE="$(date -u +%F)"
render_version_file "$TAG" "$ISSUE_NUMBER" "$RUN_DATE" "$PORT" "$COMMIT_SHA" "$BUILD_TAG" > "$VERSION_FILE"

# Add the version to the llama-cpp list, through the manifest tool only.
"$PWD/scripts/release_manifest_tool.sh" --add llama-cpp "llamacpp-$TAG" \
    || check_failed "llamacpp-$TAG could not be added to $MANIFEST."

# Commit both files together, then clear the cleanup trap because the work is complete.
commit_version_addition "$TAG" "$ISSUE_NUMBER" "$VERSION_FILE" "$MANIFEST" \
    || check_failed "The commit for $TAG was rejected."
trap - EXIT
printf '%s\n' "$VERSION_FILE"
