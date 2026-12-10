#!/usr/bin/env bash
# Default push script for build-release-images.sh. It pushes nothing and succeeds, because no registry push is configured yet.
# Replace it by setting IMAGE_PUSH_SCRIPT to a real push script; the real one is tracked by issue #56.
# The arguments are an optional --check, an optional --overwrite-existing and one or more image tags, and all of them are accepted and ignored.
# The warning goes to standard error so that stdout stays clean for the release listing.
set -euo pipefail
unset CDPATH

# Warning that states no image was pushed, so a release run cannot mistake this stub for a real push.
echo "Warning: no push script is configured; nothing was pushed." >&2
exit 0
