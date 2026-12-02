#!/usr/bin/env bash
# Tests where the repository keeps its build files: the Dockerfile lives at
# src/docker/Dockerfile.rocm, and build-rocm.sh finds it there.
set -uo pipefail

HERE="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
SRC="$(cd "$HERE/.." && pwd)"
# Commit that holds the Dockerfile at the repository root, before the move.
ORIGINAL_COMMIT=29baba8
# Scratch trees for the script runs, kept under the gitignored .tmp/.
LAYOUT_TREES="$SRC/.tmp/layout-tests"
trap 'rm -rf "$LAYOUT_TREES"' EXIT

PASS=0
FAIL=0

note_pass() { PASS=$((PASS + 1)); printf '  ok   %s\n' "$1"; }
note_fail() { FAIL=$((FAIL + 1)); printf '  FAIL %s\n' "$1"; }

echo "== the Dockerfile is at src/docker/Dockerfile.rocm =="
if [ -f "$SRC/src/docker/Dockerfile.rocm" ]; then note_pass "src/docker/Dockerfile.rocm exists"
else note_fail "src/docker/Dockerfile.rocm not found"; fi
if [ ! -e "$SRC/Dockerfile.rocm" ]; then note_pass "Dockerfile.rocm is absent from the root"
else note_fail "Dockerfile.rocm still exists at the root"; fi

echo
echo "== the moved Dockerfile is byte-identical to the original =="
if git -C "$SRC" show "$ORIGINAL_COMMIT:Dockerfile.rocm" | cmp -s - "$SRC/src/docker/Dockerfile.rocm"; then
    note_pass "content matches $ORIGINAL_COMMIT:Dockerfile.rocm"
else
    note_fail "content differs from $ORIGINAL_COMMIT:Dockerfile.rocm"
fi

# copy_tree <name>: copies the build inputs into a scratch tree and prints its path.
copy_tree() {
    local tree="$LAYOUT_TREES/$1"
    rm -rf "$tree"
    mkdir -p "$tree/src/docker"
    cp -r "$SRC/build-rocm.sh" "$SRC/scripts" "$SRC/build-conf" "$SRC/conf" "$tree/"
    cp "$SRC/src/docker/Dockerfile.rocm" "$tree/src/docker/"
    printf '%s\n' "$tree"
}

echo
echo "== an unknown llama.cpp key is accepted when the moved Dockerfile declares its ARG =="
# Scenario: CMAKE_BUILD_VERBOSE is declared as an ARG in the Dockerfile and is
# not an axis key, so the version-file guard must accept it from its new path.
TREE="$(copy_tree arg-key)"
cat > "$TREE/conf/llamacpp-arg.env" <<'ENV'
LLAMA_CPP_VERSION=v0.5.0
CMAKE_BUILD_VERBOSE=--verbose
ENV
"$TREE/build-rocm.sh" --arch-env "$TREE/conf/amd-gfx1200.env" --rocm-env "$TREE/conf/amd-7.14.1.env" \
    --config-env "$TREE/conf/build-config.env" --llamacpp-env "$TREE/conf/llamacpp-arg.env" \
    --source "$SRC" --dry-run >"$LAYOUT_TREES/arg.out" 2>"$LAYOUT_TREES/arg.err"
rc=$?
if [ "$rc" = "0" ]; then note_pass "exit 0 with a declared ARG"; else note_fail "exit was $rc, want 0"; fi
if grep -qxF -- "--build-arg CMAKE_BUILD_VERBOSE=--verbose" "$LAYOUT_TREES/arg.out"; then
    note_pass "emits: --build-arg CMAKE_BUILD_VERBOSE=--verbose"
else
    note_fail "expected line: --build-arg CMAKE_BUILD_VERBOSE=--verbose"
fi

echo
printf '=== %d passed, %d failed ===\n' "$PASS" "$FAIL"
[ "$FAIL" -eq 0 ]
