#!/usr/bin/env bash
# Default matrix hook for build-release-images.sh. It approves every combination, because no compatibility matrix exists yet.
# Replace it by setting MATRIX_SCRIPT to a real hook; this stub only warns that nothing was checked.
# The arguments are --llamacpp, --rocm and --arch with one value each, and they are ignored here apart from being shown in the warning.
# Stdout is left empty, and the warning goes to standard error so the release listing stays clean.
set -euo pipefail
unset CDPATH

# Warning that names the combination and states that no compatibility check was made.
echo "Warning: no matrix check was done for $*; the default hook approves every combination." >&2
exit 0
