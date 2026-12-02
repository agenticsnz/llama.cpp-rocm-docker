#!/usr/bin/env bash
# Tests where build-rocm.sh fetches llama.cpp when --source is omitted.
# Each scenario runs a copy of the build tree under .tmp/ with stub git and
# docker on PATH, so no network clone or image build happens.
set -uo pipefail

HERE="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
SRC="$(cd "$HERE/.." && pwd)"
# Scratch root for every scenario, inside the repo's .tmp/ as the workspace rules require.
WORK="$SRC/.tmp/source-cache-tests"
BIN="$WORK/bin"
trap 'rm -rf "$WORK"' EXIT

REPOSITORY_URL='https://github.com/ggml-org/llama.cpp.git'
TAG="$(sed -n 's/^LLAMA_CPP_VERSION=//p' "$SRC/conf/llamacpp-v0.5.0.env" | head -1)"

PASS=0
FAIL=0

note_pass() { PASS=$((PASS + 1)); printf '  ok   %s\n' "$1"; }
note_fail() { FAIL=$((FAIL + 1)); printf '  FAIL %s\n' "$1"; }

# Stub git: logs every call, and for clone creates the target checkout with
# .git and the upstream Dockerfile unless STUB_GIT_FAIL is set.
mkdir -p "$BIN"
cat > "$BIN/git" <<'STUB'
#!/usr/bin/env bash
printf '%s\n' "$*" >> "$STUB_GIT_LOG"
[ "$1" = clone ] || exit 0
[ -z "${STUB_GIT_FAIL:-}" ] || exit 1
target="${!#}"
mkdir -p "$target/.git" "$target/.devops"
: > "$target/.devops/rocm.Dockerfile"
STUB
# Stub docker: logs the build context and succeeds.
cat > "$BIN/docker" <<'STUB'
#!/usr/bin/env bash
printf 'context %s\n' "${@: -1}" >> "$STUB_DOCKER_LOG"
STUB
chmod +x "$BIN/git" "$BIN/docker"

# new_scenario <name>: fresh build tree and logs for one scenario.
# Sets TREE, GIT_LOG and DOCKER_LOG, with no .tmp/ in the tree.
new_scenario() {
    TREE="$WORK/$1/tree"
    GIT_LOG="$WORK/$1/git.log"
    DOCKER_LOG="$WORK/$1/docker.log"
    rm -rf "$WORK/$1"
    mkdir -p "$TREE/src/docker"
    cp -r "$SRC/scripts" "$SRC/build-conf" "$SRC/conf" "$TREE/"
    cp "$SRC/src/docker/Dockerfile.rocm" "$TREE/src/docker/"
    export STUB_GIT_LOG="$GIT_LOG" STUB_DOCKER_LOG="$DOCKER_LOG"
    unset STUB_GIT_FAIL
}

# run_build <stdout> <stderr> [extra args...]: runs the tree's build script
# with the four axis files and prints its exit status.
run_build() {
    local out="$1" err="$2"
    shift 2
    PATH="$BIN:$PATH" "$TREE/scripts/build-rocm.sh" \
        --arch-env "$TREE/conf/amd-gfx1200.env" --rocm-env "$TREE/conf/amd-7.14.1.env" \
        --config-env "$TREE/conf/build-config.env" --llamacpp-env "$TREE/conf/llamacpp-v0.5.0.env" \
        "$@" >"$out" 2>"$err"
    echo $?
}

# logged_line <file> <exact line>: true when the log holds that line.
logged_line() {
    [ -f "$1" ] && grep -qxF -- "$2" "$1"
}

echo "== an omitted --source clones into .tmp/llama.cpp/<tag> =="
new_scenario clone-target
rc=$(run_build "$WORK/clone-target.out" "$WORK/clone-target.err")
if [ "$rc" = 0 ]; then note_pass "exit status is 0"; else note_fail "exit was $rc"; fi
if logged_line "$GIT_LOG" "clone --depth 1 --branch $TAG $REPOSITORY_URL $TREE/.tmp/llama.cpp/$TAG"; then
    note_pass "clone targets .tmp/llama.cpp/$TAG"
else
    note_fail "clone did not target .tmp/llama.cpp/$TAG"
fi

echo
echo "== a valid cached checkout is reused without cloning =="
new_scenario cache-reuse
mkdir -p "$TREE/.tmp/llama.cpp/$TAG/.git" "$TREE/.tmp/llama.cpp/$TAG/.devops"
: > "$TREE/.tmp/llama.cpp/$TAG/.devops/rocm.Dockerfile"
rc=$(run_build "$WORK/cache-reuse.out" "$WORK/cache-reuse.err")
if [ "$rc" = 0 ]; then note_pass "exit status is 0"; else note_fail "exit was $rc"; fi
if [ ! -f "$GIT_LOG" ]; then note_pass "no git call was made"; else note_fail "git was called: $(cat "$GIT_LOG")"; fi
if logged_line "$DOCKER_LOG" "context $TREE/.tmp/llama.cpp/$TAG"; then
    note_pass "build context is the cached checkout"
else
    note_fail "build context is not the cached checkout"
fi

echo
echo "== an invalid cached checkout is removed before cloning =="
new_scenario cache-invalid
mkdir -p "$TREE/.tmp/llama.cpp/$TAG"
: > "$TREE/.tmp/llama.cpp/$TAG/stale.txt"
rc=$(run_build "$WORK/cache-invalid.out" "$WORK/cache-invalid.err")
if [ "$rc" = 0 ]; then note_pass "exit status is 0"; else note_fail "exit was $rc"; fi
if [ ! -e "$TREE/.tmp/llama.cpp/$TAG/stale.txt" ]; then
    note_pass "stale cache contents are removed"
else
    note_fail "stale cache contents remain"
fi
if logged_line "$GIT_LOG" "clone --depth 1 --branch $TAG $REPOSITORY_URL $TREE/.tmp/llama.cpp/$TAG"; then
    note_pass "clone targets the cleared cache path"
else
    note_fail "clone did not target the cleared cache path"
fi

echo
echo "== a cache with .git but no upstream Dockerfile is replaced =="
new_scenario cache-no-dockerfile
mkdir -p "$TREE/.tmp/llama.cpp/$TAG/.git"
: > "$TREE/.tmp/llama.cpp/$TAG/stale.txt"
rc=$(run_build "$WORK/cache-no-dockerfile.out" "$WORK/cache-no-dockerfile.err")
if [ "$rc" = 0 ]; then note_pass "exit status is 0"; else note_fail "exit was $rc"; fi
if [ ! -e "$TREE/.tmp/llama.cpp/$TAG/stale.txt" ]; then
    note_pass "unusable cache contents are removed"
else
    note_fail "unusable cache contents remain"
fi
if logged_line "$GIT_LOG" "clone --depth 1 --branch $TAG $REPOSITORY_URL $TREE/.tmp/llama.cpp/$TAG"; then
    note_pass "clone replaces the unusable cache"
else
    note_fail "clone did not replace the unusable cache"
fi

echo
echo "== a failed clone names the tag and repository =="
new_scenario clone-fails
export STUB_GIT_FAIL=1
rc=$(run_build "$WORK/clone-fails.out" "$WORK/clone-fails.err")
if [ "$rc" != 0 ]; then note_pass "exit status is $rc"; else note_fail "exit was 0 after a failed clone"; fi
if grep -qF -- "$TAG" "$WORK/clone-fails.err" && grep -qF -- "$REPOSITORY_URL" "$WORK/clone-fails.err"; then
    note_pass "stderr names $TAG and $REPOSITORY_URL"
else
    note_fail "stderr does not name $TAG and $REPOSITORY_URL"
fi

echo
echo "== --source skips the cache entirely =="
new_scenario source-flag
mkdir -p "$TREE/source-tree/.devops"
: > "$TREE/source-tree/.devops/rocm.Dockerfile"
rc=$(run_build "$WORK/source-flag.out" "$WORK/source-flag.err" --source "$TREE/source-tree")
if [ "$rc" = 0 ]; then note_pass "exit status is 0"; else note_fail "exit was $rc"; fi
if [ ! -f "$GIT_LOG" ]; then note_pass "no git call was made"; else note_fail "git was called: $(cat "$GIT_LOG")"; fi
if [ ! -e "$TREE/.tmp/llama.cpp" ]; then note_pass "no .tmp/llama.cpp directory was created"; else note_fail ".tmp/llama.cpp was created"; fi

echo
echo "== a fresh build creates .tmp when it is absent =="
new_scenario tmp-absent
if [ ! -e "$TREE/.tmp" ]; then note_pass ".tmp is absent before the build"; else note_fail ".tmp exists before the build"; fi
rc=$(run_build "$WORK/tmp-absent.out" "$WORK/tmp-absent.err")
if [ "$rc" = 0 ]; then note_pass "exit status is 0"; else note_fail "exit was $rc"; fi
if [ -d "$TREE/.tmp/llama.cpp/$TAG/.git" ]; then note_pass ".tmp/llama.cpp/$TAG is created"; else note_fail ".tmp/llama.cpp/$TAG was not created"; fi

echo
printf '=== %d passed, %d failed ===\n' "$PASS" "$FAIL"
[ "$FAIL" -eq 0 ]
