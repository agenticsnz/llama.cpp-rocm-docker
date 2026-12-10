#!/usr/bin/env bash
# Shared by tests/test_cicd_*.sh. Sourced, not run.
set -uo pipefail

SRC="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
export UPSTREAM_URL=https://github.com/ggml-org/llama.cpp.git
BASE=releases/release-1.2.0
REAL_GIT="$(command -v git)"; export REAL_GIT

write_stub() {  # write_stub <name>, body on stdin
    { echo '#!/usr/bin/env bash'; cat; } > "$FIXTURE/bin/$1"
    chmod +x "$FIXTURE/bin/$1"
}

make_stubs() {
    write_stub git <<'EOF'
[ -n "$STUB_GIT_FAIL" ] && [ "$1" = "$STUB_GIT_FAIL" ] && exit 128
[ -e "$LOG/index-locked" ] && [ "$1" = reset ] && exit 128
case "$1" in fetch|push|ls-remote) echo "$1 ${GIT_TERMINAL_PROMPT:-unset}" >> "$LOG/prompt" ;; esac
[ "$1" = ls-remote ] && [ "$STUB_ORIGIN_QUERY_FAIL" = 1 ] && exit 128
for arg in "$@"; do
    [ "$arg" = "$UPSTREAM_URL" ] || continue
    echo "$*" >> "$LOG/upstream-git"
    [ "$STUB_LSREMOTE_FAIL" = 1 ] && exit 128
    while [ "$1" != "$UPSTREAM_URL" ]; do shift; done
    shift
    [ "$#" -eq 0 ] && exec cat "$STUB_TAGS_FILE"
    for ref in "$@"; do awk -v r="$ref" '$2 == r' "$STUB_TAGS_FILE"; done
    exit 0
done
exec "$REAL_GIT" "$@"
EOF
    write_stub gh <<'EOF'
echo "$*" >> "$LOG/gh"
case "$1 $2" in
    "issue view")
        [ "$STUB_GH_ISSUE_FAIL" = 1 ] && exit 1
        case "$*" in
            *"--json title"*) printf '%s\n' "$STUB_ISSUE_TITLE" ;;
            *"--json labels"*) for l in $STUB_ISSUE_LABELS; do echo "$l"; done ;;
            *"--json url"*)
                case "$STUB_ISSUE_KIND" in
                    pull) echo "https://github.com/example/repo/pull/$3" ;;
                    other) echo "https://example.com/elsewhere" ;;
                    *) echo "https://github.com/example/repo/issues/$3" ;;
                esac ;;
        esac ;;
    "pr create")
        shift 2
        while [ "$#" -gt 1 ]; do printf '%s' "$2" > "$LOG/pr$1"; shift 2; done
        [ "$STUB_GH_PR_FAIL" = 1 ] && exit 1
        echo "$STUB_PR_URL" ;;
esac
EOF
    write_stub curl <<'EOF'
echo "$*" >> "$LOG/curl"
[ "$STUB_CURL_TIMEOUT" = 1 ] && { printf '000'; exit 28; }
for arg in "$@"; do
    if [[ "$arg" == --location || "$arg" =~ ^-[a-zA-Z]*L ]]; then printf '404'; exit 0; fi
done
printf '%s' "$STUB_CURL_CODE"
EOF
    write_stub date <<'EOF'
case " $* " in *" -u "*) echo "$STUB_DATE" ;; *) echo 1999-01-01 ;; esac
EOF
}

default_stub_settings() {
    export STUB_ISSUE_TITLE='[Add llama.cpp]: v0.6.0' STUB_ISSUE_LABELS=add-targets STUB_ISSUE_KIND=issue
    export STUB_GH_ISSUE_FAIL=0 STUB_GH_PR_FAIL=0 STUB_PR_URL=https://github.com/example/repo/pull/7
    export STUB_LSREMOTE_FAIL=0 STUB_CURL_CODE=302 STUB_CURL_TIMEOUT=0 STUB_DATE=2026-12-09
    export STUB_TAGS_FILE="$FIXTURE/tags"
    export STUB_ORIGIN_QUERY_FAIL=0 STUB_GIT_FAIL=
    # b99999 sits on another commit, so picking the highest tag overall fails every test.
    printf '%s\t%s\n' \
        69ecae922d2b60c1fa8c590279f4e2099af75111 refs/tags/v0.6.0 \
        d81235049384534c167caea52b85a694f6103d14 'refs/tags/v0.6.0^{}' \
        d81235049384534c167caea52b85a694f6103d14 refs/tags/b11429 \
        1111111111111111111111111111111111111111 refs/tags/b99999 > "$STUB_TAGS_FILE"
}

new_fixture() {
    mkdir -p "$SRC/.tmp"
    FIXTURE="$(mktemp -d "$SRC/.tmp/cicd.XXXXXX")"
    trap 'rm -rf "$FIXTURE"' EXIT
    REPO="$FIXTURE/repo" ORIGIN="$FIXTURE/origin.git"
    export LOG="$FIXTURE/log"
    export GIT_CONFIG_GLOBAL=/dev/null GIT_CONFIG_NOSYSTEM=1
    export GIT_CEILING_DIRECTORIES="$SRC/.tmp"
    export GIT_AUTHOR_NAME=test GIT_AUTHOR_EMAIL=test@example.invalid
    export GIT_COMMITTER_NAME=test GIT_COMMITTER_EMAIL=test@example.invalid
    mkdir -p "$LOG" "$FIXTURE/bin" "$REPO/conf" "$REPO/build-conf"
    git init -q --bare "$ORIGIN"
    git init -q -b "$BASE" "$REPO"
    cp -r "$SRC/scripts" "$SRC/.cicd" "$REPO/"
    cp "$SRC/conf/llamacpp-v0.5.0.env" "$REPO/conf/"
    printf 'release_version: "1.2.0"\nis_dev: true\nsupport:\n  llama-cpp:\n    - llamacpp-v0.5.0\n  amd-rocm: []\n  amd-arch: []\n' \
        > "$REPO/build-conf/project-release.yaml"
    echo fixture > "$REPO/README.md"
    git -C "$REPO" add -A
    git -C "$REPO" commit -q -m fixture
    git -C "$REPO" remote add origin "$ORIGIN"
    git -C "$REPO" push -q -u origin "$BASE"
    CS="$REPO/.cicd/scripts" MANIFEST="$REPO/build-conf/project-release.yaml"
    make_stubs
    default_stub_settings
    export PATH="$FIXTURE/bin:$PATH"
    cd "$REPO" || exit 1
}

run() { "$@" > "$LOG/out" 2> "$LOG/err" < /dev/null; STATUS=$?; }
fail() { echo "    $*" >&2; exit 1; }
expect_eq() { [ "$1" = "$2" ] || fail "got [$1] want [$2]"; }
expect_status() { [ "$STATUS" -eq "$1" ] || fail "exit $STATUS want $1: $(cat "$LOG/err")"; }
expect_stderr() { grep -qF -- "$1" "$LOG/err" || fail "stderr lacks [$1]: $(cat "$LOG/err")"; }
expect_absent() { [ ! -e "$1" ] || fail "$1 exists"; }
expect_clean_failure() {
    expect_absent "$REPO/conf/llamacpp-v0.6.0.env"
    git -C "$REPO" diff --quiet HEAD -- build-conf conf || fail "manifest or conf changed"
}

expect_prompts_disabled() {
    [ -s "$LOG/prompt" ] || fail "no remote git command was recorded"
    expect_eq "$(awk '$2 != "0"' "$LOG/prompt" | wc -l)" 0
}

run_tests() {
    local name passed=0 failed=0
    for name in ${1:-$(declare -F | awk '$3 ~ /^test_/ {print $3}')}; do
        if ( new_fixture; "$name" ); then passed=$((passed + 1)); echo "  ok   $name"
        else failed=$((failed + 1)); echo "  FAIL $name"; fi
    done
    echo "=== $passed passed, $failed failed ==="
    [ "$failed" -eq 0 ]
}
