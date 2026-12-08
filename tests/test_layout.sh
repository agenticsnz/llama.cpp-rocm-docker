#!/usr/bin/env bash
# Tests where the repository keeps its build files: the Dockerfile lives at
# src/docker/Dockerfile.rocm, and scripts/build-rocm.sh finds it there.
set -uo pipefail

HERE="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
SRC="$(cd "$HERE/.." && pwd)"
# The commit that moved the Dockerfile without changing its content. Later edits
# to the Dockerfile are checked against this baseline.
MOVED_COMMIT=af52abb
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
echo "== the moved Dockerfile differs from the moved original only by the HF_UI_VERSION change =="
MOVED_DIFF="$(diff <(git -C "$SRC" show "$MOVED_COMMIT:src/docker/Dockerfile.rocm") "$SRC/src/docker/Dockerfile.rocm" | grep '^[<>]')"
REMOVED_LINES="$(printf '%s\n' "$MOVED_DIFF" | grep '^<')"
ADDED_LINES="$(printf '%s\n' "$MOVED_DIFF" | grep '^>')"
if [ "$(printf '%s\n' "$REMOVED_LINES" | grep -c '^<')" -eq 1 ] \
    && [ "$(printf '%s\n' "$REMOVED_LINES" | grep -c 'RUN HIPCXX=')" -eq 1 ] \
    && [ "$(printf '%s\n' "$ADDED_LINES" | grep -c '^>')" -eq 2 ] \
    && [ -z "$(printf '%s\n' "$ADDED_LINES" | grep -v 'HF_UI_VERSION')" ]; then
    note_pass "one RUN line and two HF_UI_VERSION lines differ from $MOVED_COMMIT"
else
    note_fail "content differs from $MOVED_COMMIT:src/docker/Dockerfile.rocm beyond the HF_UI_VERSION change"
fi

# copy_tree <name>: copies the build inputs into a scratch tree and prints its path.
copy_tree() {
    local tree="$LAYOUT_TREES/$1"
    rm -rf "$tree"
    mkdir -p "$tree/src/docker"
    cp -r "$SRC/scripts" "$SRC/build-conf" "$SRC/conf" "$tree/"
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
"$TREE/scripts/build-rocm.sh" --arch-env "$TREE/conf/amd-gfx1200.env" --rocm-env "$TREE/conf/amd-7.14.1.env" \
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
echo "== the build script is at scripts/build-rocm.sh =="
if [ -f "$SRC/scripts/build-rocm.sh" ]; then note_pass "scripts/build-rocm.sh exists"
else note_fail "scripts/build-rocm.sh not found"; fi
if [ ! -e "$SRC/build-rocm.sh" ]; then note_pass "build-rocm.sh is absent from the root"
else note_fail "build-rocm.sh still exists at the root"; fi

echo
echo "== a relative invocation from the root resolves the Dockerfile =="
# Scenario: a real build (no --dry-run) run as scripts/build-rocm.sh from the
# repository root, with a stubbed docker that records its argv. The -f argument
# must name src/docker/Dockerfile.rocm under the repository root.
FAKE_SOURCE="$LAYOUT_TREES/fakesrc"
mkdir -p "$LAYOUT_TREES/stubbin" "$FAKE_SOURCE/.devops"
: > "$FAKE_SOURCE/.devops/rocm.Dockerfile"
cat > "$LAYOUT_TREES/stubbin/docker" <<'STUB'
#!/usr/bin/env bash
printf '%s\n' "$@" > "$STUB_LOG"
STUB
chmod +x "$LAYOUT_TREES/stubbin/docker"
(
    cd "$SRC" && STUB_LOG="$LAYOUT_TREES/argv.log" PATH="$LAYOUT_TREES/stubbin:$PATH" \
        bash scripts/build-rocm.sh --arch-env "$SRC/conf/amd-gfx1200.env" --rocm-env "$SRC/conf/amd-7.14.1.env" \
        --config-env "$SRC/conf/build-config.env" --llamacpp-env "$SRC/conf/llamacpp-v0.5.0.env" \
        --source "$FAKE_SOURCE" >"$LAYOUT_TREES/rel.out" 2>"$LAYOUT_TREES/rel.err"
)
rc=$?
if [ "$rc" = "0" ]; then note_pass "relative real run exits 0"; else note_fail "relative real run exit was $rc, want 0"; fi
if [ "$(sed -n '/^-f$/{n;p;}' "$LAYOUT_TREES/argv.log")" = "$SRC/src/docker/Dockerfile.rocm" ]; then
    note_pass "-f names $SRC/src/docker/Dockerfile.rocm"
else
    note_fail "-f did not name $SRC/src/docker/Dockerfile.rocm"
fi

echo
echo "== README refers to scripts/build-rocm.sh =="
if [ -z "$(grep -nE '(^|[^/])build-rocm\.sh' "$SRC/README.md")" ]; then note_pass "every build-rocm.sh in README.md is scripts/build-rocm.sh"
else note_fail "README.md names build-rocm.sh without the scripts/ prefix"; fi

echo
echo "== the local build guide caches under .tmp/llama.cpp =="
GUIDE="$SRC/docs/local-build-guide.md"
if grep -qF -- '.tmp/llama.cpp/<tag>/' "$GUIDE" && ! grep -qF -- '`llama.cpp/<tag>/`' "$GUIDE"; then
    note_pass "guide caches under .tmp/llama.cpp/<tag>/"
else
    note_fail "guide does not name .tmp/llama.cpp/<tag>/ as the cache"
fi

echo
echo "== .gitignore no longer lists llama.cpp/ and keeps .tmp/ =="
if ! grep -q '^llama\.cpp/' "$SRC/.gitignore" && grep -q '^\.tmp/' "$SRC/.gitignore"; then
    note_pass ".gitignore drops llama.cpp/ and keeps .tmp/"
else
    note_fail ".gitignore still lists llama.cpp/ or lost .tmp/"
fi

echo
echo "== no test refers to the old root paths =="
# test_layout.sh is excluded because its absence checks name the old paths on purpose.
if [ -z "$(grep -rnE '(\./|\$SRC/|/)(build-rocm\.sh|Dockerfile\.rocm)' "$SRC/tests" --exclude=test_layout.sh \
    | grep -vE 'scripts/build-rocm\.sh|src/docker/Dockerfile\.rocm')" ]; then
    note_pass "no test names an old root path"
else
    note_fail "a test names an old root path"
fi

echo
echo "== the local llama.cpp/ cache folder is absent =="
if [ ! -d "$SRC/llama.cpp" ]; then note_pass "llama.cpp/ is absent from the repository root"
else note_fail "llama.cpp/ still exists at the repository root"; fi

echo
printf '=== %d passed, %d failed ===\n' "$PASS" "$FAIL"
[ "$FAIL" -eq 0 ]
