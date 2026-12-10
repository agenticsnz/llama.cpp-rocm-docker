# llama.cpp Version Addition Scripts Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** Three CI/CD scripts that take an add-llama.cpp-version issue to a pull request.

**Architecture:** Three entry scripts in `.cicd/scripts/`, each orchestrating functions sourced from small files beside it. Tests are plain bash in `tests/`, each running against a fresh throwaway repository with a bare `origin` and stubbed `gh`, `curl`, `date` and upstream `git ls-remote`.

**Tech Stack:** bash 5, git, gh, curl, yq v4 (through `scripts/release_manifest_tool.sh`).

**Spec:** `docs/superpowers/specs/2026-12-09-issue-52-llamacpp-version-conf-script-design.md`

## Global Constraints

- The three scripts live in `.cicd/scripts/`; their tests live in `tests/`.
- The manifest is changed only through `scripts/release_manifest_tool.sh --add`.
- llama.cpp is never cloned. The upstream URL is `https://github.com/ggml-org/llama.cpp.git`.
- Exit status: 0 success, 2 wrong arguments, 1 failed check or step. Messages go to stderr.
- On success the last line of stdout is the one result: branch name, version file path or pull request URL.
- No script prompts.
- Entry scripts start with `#!/usr/bin/env bash` and `set -euo pipefail`, are executable, and `cd` to their own repository root (`.cicd/scripts/../..`).
- Source files define functions only. A function with a fork or loop has its own test. No file has a call graph deeper than two.
- Every test function has a header comment saying what it tests, the expected outcome, and its scenario copied verbatim from this plan.
- `gh` is called exactly as `gh issue view <n> --json title --jq .title`, `gh issue view <n> --json labels --jq '.labels[].name'` and `gh pr create --base <b> --head <h> --title <t> --body <body>`. The stubs depend on this.
- Commit messages carry no attribution lines. Stage files by name; the working tree holds unrelated changes (`.devcontainer/`, `conf/amd-10.2.0.env`, `conf/llamacpp-v1.1.1.env`) that stay uncommitted.

## Review Focus

- A script run from another directory still acts on its own repository (Task 6).
- An annotated `bNNNN` tag, listed with a `^{}` line, is still found (Task 4).
- A run killed part-way through adding a version leaves no trace (Task 6).
- A title with non-ASCII characters still gives a clean branch name (Task 2).
- A previous version file with CRLF line endings gives a port with no carriage return (Task 5).

## File Structure

| File | Responsibility |
|---|---|
| `.cicd/scripts/script-args.sh` | Failing with the right status; checking an issue number |
| `.cicd/scripts/issue-lookup.sh` | Reading an issue's title and labels with `gh` |
| `.cicd/scripts/branch-naming.sh` | Turning labels and a title into branch name parts |
| `.cicd/scripts/create-issue-branch.sh` | Entry script |
| `.cicd/scripts/llamacpp-upstream.sh` | Release tag form, upstream tags, web UI bundle |
| `.cicd/scripts/llamacpp-version-file.sh` | Previous version, port, file contents |
| `.cicd/scripts/version-commit.sh` | Committing the two files, or discarding them |
| `.cicd/scripts/add-llamacpp-version.sh` | Entry script |
| `.cicd/scripts/open-issue-pr.sh` | Entry script |
| `tests/cicd_test_lib.sh` | Fixture, stubs, assertions, runner |

---

### Task 1: Test library and argument helpers

**Files:**
- Create: `tests/cicd_test_lib.sh`, `.cicd/scripts/script-args.sh`
- Test: `tests/test_cicd_script_args.sh`

**Interfaces:**
- Produces, for tests: `run_tests "$@"` (runs every `test_*` function, or only the one named, each in a subshell after `new_fixture`); `run <cmd...>` (sets `STATUS`, writes `$LOG/out` and `$LOG/err`, stdin `/dev/null`); `expect_status <n>`; `expect_eq <actual> <expected>`; `expect_stderr <text>`; `expect_absent <path>`; `expect_clean_failure` (version file absent and manifest unchanged); variables `REPO`, `ORIGIN`, `LOG`, `CS` (the fixture's `.cicd/scripts`), `BASE`, `MANIFEST`.
- Produces, for scripts: `usage_error <message> <usage>` (stderr, exit 2); `check_failed <message>` (stderr, exit 1); `is_issue_number <string>` (status 0 for digits only).

- [ ] **Step 1: Write the test library**

```bash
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
    export STUB_ISSUE_TITLE='[Add llama.cpp]: v0.6.0' STUB_ISSUE_LABELS=add-targets
    export STUB_GH_ISSUE_FAIL=0 STUB_GH_PR_FAIL=0 STUB_PR_URL=https://github.com/example/repo/pull/7
    export STUB_LSREMOTE_FAIL=0 STUB_CURL_CODE=302 STUB_CURL_TIMEOUT=0 STUB_DATE=2026-12-09
    export STUB_TAGS_FILE="$FIXTURE/tags"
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

run_tests() {
    local name passed=0 failed=0
    for name in ${1:-$(declare -F | awk '$3 ~ /^test_/ {print $3}')}; do
        if ( new_fixture; "$name" ); then passed=$((passed + 1)); echo "  ok   $name"
        else failed=$((failed + 1)); echo "  FAIL $name"; fi
    done
    echo "=== $passed passed, $failed failed ==="
    [ "$failed" -eq 0 ]
}
```

- [ ] **Step 2: Write the failing tests** in `tests/test_cicd_script_args.sh`. Every test file starts with `source "$(dirname "${BASH_SOURCE[0]}")/cicd_test_lib.sh"` and ends with `run_tests "$@"`.

**Usage errors exit 2 and show the usage**

```gherkin
Scenario: Usage errors exit 2 and show the usage
  Given the message "bad" and the usage "tool <n>"
  When usage_error runs
  Then it exits 2 with both on stderr
```

```bash
test_usage_error() {
    run bash -c 'source "$1/script-args.sh"; usage_error bad "tool <n>"' _ "$CS"
    expect_status 2; expect_stderr bad; expect_stderr 'tool <n>'
}
```

**A failed check exits 1**

```gherkin
Scenario: A failed check exits 1
  Given the message "no such thing"
  When check_failed runs
  Then it exits 1 with the message on stderr
```

```bash
test_check_failed() {
    run bash -c 'source "$1/script-args.sh"; check_failed "no such thing"' _ "$CS"
    expect_status 1; expect_stderr 'no such thing'
}
```

**Digits are an issue number**

```gherkin
Scenario: Digits are an issue number
  Given the string "123"
  When is_issue_number checks it
  Then it succeeds
```

```bash
test_digits_are_an_issue_number() { source "$CS/script-args.sh" || exit 1; is_issue_number 123 || fail rejected; }
```

**Other text is not an issue number**

```gherkin
Scenario: Other text is not an issue number
  Given the string "12;ls"
  When is_issue_number checks it
  Then it fails
```

```bash
test_text_is_not_an_issue_number() { source "$CS/script-args.sh" || exit 1; ! is_issue_number '12;ls' || fail accepted; }
```

**An empty string is not an issue number**

```gherkin
Scenario: An empty string is not an issue number
  Given an empty string
  When is_issue_number checks it
  Then it fails
```

```bash
test_empty_is_not_an_issue_number() { source "$CS/script-args.sh" || exit 1; ! is_issue_number '' || fail accepted; }
```

- [ ] **Step 3: Verify red**

Run: `bash tests/test_cicd_script_args.sh`
Expected: FAIL (`cp` finds no `.cicd`, so every test fails)

- [ ] **Step 4: Implement the three functions** in `.cicd/scripts/script-args.sh`

- [ ] **Step 5: Verify green**

Run: `bash tests/test_cicd_script_args.sh`
Expected: `=== 5 passed, 0 failed ===`

- [ ] **Step 6: Commit** `tests/cicd_test_lib.sh`, `tests/test_cicd_script_args.sh`, `.cicd/scripts/script-args.sh` as "Add the CI/CD script test library and argument helpers"

---

### Task 2: Branch name parts

**Files:**
- Create: `.cicd/scripts/branch-naming.sh`
- Test: `tests/test_cicd_branch_naming.sh`

**Interfaces:**
- Produces: `select_branch_label` (labels on stdin, one per line; prints the one of `bug enhancement infrastructure add-targets`; status 1 unless exactly one); `describe_issue_title <title>` (prints up to five kebab-case words; status 1 if fewer than three); `kebab_word <word>` (prints the word lowercased, each run outside `a-z0-9` as one hyphen, ends trimmed). Use `LC_ALL=C`; split the title with `tr -s '[:space:]' '\n'` so nothing is glob-expanded.

- [ ] **Step 1: Write the failing tests.** Each test sources `$CS/branch-naming.sh` first.

**The one accepted label is selected**

```gherkin
Scenario: The one accepted label is selected
  Given the labels llama-cpp and add-targets
  When select_branch_label reads them
  Then it prints add-targets
```

```bash
test_one_label_is_selected() { source "$CS/branch-naming.sh" || exit 1; expect_eq "$(printf 'llama-cpp\nadd-targets\n' | select_branch_label)" add-targets; }
```

**No labels selects nothing**

```gherkin
Scenario: No labels selects nothing
  Given no labels
  When select_branch_label reads them
  Then it fails
```

```bash
test_no_labels() { source "$CS/branch-naming.sh" || exit 1; ! select_branch_label < /dev/null || fail accepted; }
```

**Two accepted labels select nothing**

```gherkin
Scenario: Two accepted labels select nothing
  Given the labels bug and add-targets
  When select_branch_label reads them
  Then it fails
```

```bash
test_two_labels() { source "$CS/branch-naming.sh" || exit 1; ! printf 'bug\nadd-targets\n' | select_branch_label || fail accepted; }
```

**A word becomes kebab case**

```gherkin
Scenario: A word becomes kebab case
  Given the word "[llama.cpp]:"
  When kebab_word converts it
  Then it prints llama-cpp
```

```bash
test_kebab_word() { source "$CS/branch-naming.sh" || exit 1; expect_eq "$(kebab_word '[llama.cpp]:')" llama-cpp; }
```

**A three-word title is described**

```gherkin
Scenario: A three-word title is described
  Given the title "[Add llama.cpp]: v0.6.0"
  When describe_issue_title converts it
  Then it prints add-llama-cpp-v0-6-0
```

```bash
test_three_words() { source "$CS/branch-naming.sh" || exit 1; expect_eq "$(describe_issue_title '[Add llama.cpp]: v0.6.0')" add-llama-cpp-v0-6-0; }
```

**A title with no words is rejected**

```gherkin
Scenario: A title with no words is rejected
  Given an empty title
  When describe_issue_title converts it
  Then it fails
```

```bash
test_no_words() { source "$CS/branch-naming.sh" || exit 1; ! describe_issue_title '' || fail accepted; }
```

**A one-word title is rejected**

```gherkin
Scenario: A one-word title is rejected
  Given the title "Crash"
  When describe_issue_title converts it
  Then it fails
```

```bash
test_one_word() { source "$CS/branch-naming.sh" || exit 1; ! describe_issue_title Crash || fail accepted; }
```

**Non-ASCII characters are removed**

```gherkin
Scenario: Non-ASCII characters are removed
  Given the title "Café build fails — badly"
  When describe_issue_title converts it
  Then it prints caf-build-fails-badly
```

```bash
test_non_ascii() { source "$CS/branch-naming.sh" || exit 1; expect_eq "$(describe_issue_title 'Café build fails — badly')" caf-build-fails-badly; }
```

- [ ] **Step 2: Verify red** — `bash tests/test_cicd_branch_naming.sh`, expected: all FAIL (no such file)
- [ ] **Step 3: Implement the three functions** in `.cicd/scripts/branch-naming.sh`
- [ ] **Step 4: Verify green** — same command, expected: `=== 8 passed, 0 failed ===`
- [ ] **Step 5: Commit** both files as "Add branch naming for issue branches"

---

### Task 3: create-issue-branch.sh

**Files:**
- Create: `.cicd/scripts/issue-lookup.sh`, `.cicd/scripts/create-issue-branch.sh`
- Test: `tests/test_cicd_create_issue_branch.sh`

**Interfaces:**
- Consumes: Task 1 and Task 2 functions.
- Produces: `read_issue_title <n>`, `read_issue_labels <n>` (the `gh` calls in Global Constraints); `create-issue-branch.sh <issue-number> <base-branch>`.

- [ ] **Step 1: Write the failing tests**

The file defines these two helpers before the tests:

```bash
NAME=add-targets/issue-123-add-llama-cpp-v0-6-0
branch() { run "$CS/create-issue-branch.sh" "${1:-123}" "${2:-$BASE}"; }
current() { git -C "$REPO" branch --show-current; }
expect_no_branch() { expect_status 1; expect_eq "$(current)" "$BASE"; expect_eq "$(git -C "$REPO" branch --list | wc -l)" 1; }
```

**create-issue-branch.sh without a base branch is a usage error**

```gherkin
Scenario: create-issue-branch.sh without a base branch is a usage error
  Given a repository on branch main
  When create-issue-branch.sh 123 runs
  Then it exits 2 with usage on stderr
```

```bash
test_no_base() { run "$CS/create-issue-branch.sh" 123; expect_status 2; expect_stderr Usage; }
```

**create-issue-branch.sh without any argument is a usage error**

```gherkin
Scenario: create-issue-branch.sh without any argument is a usage error
  Given a repository on branch main
  When create-issue-branch.sh runs with no arguments
  Then it exits 2 with usage on stderr
```

```bash
test_no_arguments() { run "$CS/create-issue-branch.sh"; expect_status 2; expect_stderr Usage; }
```

**A non-numeric issue number is a usage error**

```gherkin
Scenario: A non-numeric issue number is a usage error
  Given a repository on branch main
  When create-issue-branch.sh "12;ls" releases/release-1.2.0 runs
  Then it exits 2 with usage on stderr
```

```bash
test_non_numeric() { branch '12;ls'; expect_status 2; expect_stderr Usage; }
```

**An extra argument is a usage error**

```gherkin
Scenario: An extra argument is a usage error
  Given a repository on branch main
  When create-issue-branch.sh 123 releases/release-1.2.0 extra runs
  Then it exits 2 with usage on stderr
```

```bash
test_extra_argument() { run "$CS/create-issue-branch.sh" 123 "$BASE" extra; expect_status 2; expect_stderr Usage; }
```

**An add-support issue gets its branch**

```gherkin
Scenario: An add-support issue gets its branch
  Given issue 123 has the label add-targets and the title "[Add llama.cpp]: v0.6.0"
  And origin has the branch releases/release-1.2.0
  When create-issue-branch.sh 123 releases/release-1.2.0 runs
  Then the current branch is add-targets/issue-123-add-llama-cpp-v0-6-0
```

```bash
test_add_support_branch() { branch; expect_status 0; expect_eq "$(current)" "$NAME"; }
```

**The new branch starts at the base branch on origin**

```gherkin
Scenario: The new branch starts at the base branch on origin
  Given the local releases/release-1.2.0 is one commit behind origin
  When create-issue-branch.sh 123 releases/release-1.2.0 runs
  Then the new branch points at the commit origin has for releases/release-1.2.0
```

```bash
test_starts_at_origin_base() {
    git commit -q --allow-empty -m ahead; git push -q origin "$BASE"; git reset -q --hard HEAD~1
    branch; expect_status 0
    expect_eq "$(git rev-parse HEAD)" "$(git -C "$ORIGIN" rev-parse "$BASE")"
}
```

**The branch script does not commit**

```gherkin
Scenario: The branch script does not commit
  Given origin's releases/release-1.2.0 is at commit C
  When create-issue-branch.sh 123 releases/release-1.2.0 succeeds
  Then the new branch points at C
```

```bash
test_no_commit() { local c; c="$(git rev-parse HEAD)"; branch; expect_status 0; expect_eq "$(git rev-parse HEAD)" "$c"; }
```

**The branch script does not push**

```gherkin
Scenario: The branch script does not push
  Given a valid add-support issue 123
  When create-issue-branch.sh 123 releases/release-1.2.0 succeeds
  Then origin has no new branch
```

```bash
test_no_push() { branch; expect_status 0; expect_eq "$(git -C "$ORIGIN" for-each-ref --format='%(refname:short)')" "$BASE"; }
```

**The branch name is the last line of stdout**

```gherkin
Scenario: The branch name is the last line of stdout
  Given issue 123 has the label add-targets and the title "[Add llama.cpp]: v0.6.0"
  When create-issue-branch.sh 123 releases/release-1.2.0 succeeds
  Then the last line of stdout is add-targets/issue-123-add-llama-cpp-v0-6-0
```

```bash
test_prints_name() { branch; expect_eq "$(tail -n1 "$LOG/out")" "$NAME"; }
```

**A long title is cut to five words**

```gherkin
Scenario: A long title is cut to five words
  Given issue 124 has the label bug and the title "Container toolkit is not detected on rootless hosts"
  When create-issue-branch.sh 124 releases/release-1.2.0 runs
  Then the current branch is bug/issue-124-container-toolkit-is-not-detected
```

```bash
test_long_title() {
    export STUB_ISSUE_LABELS=bug STUB_ISSUE_TITLE='Container toolkit is not detected on rootless hosts'
    branch 124; expect_eq "$(current)" bug/issue-124-container-toolkit-is-not-detected
}
```

**Shell characters in a title do not reach the branch name**

```gherkin
Scenario: Shell characters in a title do not reach the branch name
  Given issue 125 has the label bug and the title "Crash on $(reboot) start"
  When create-issue-branch.sh 125 releases/release-1.2.0 runs
  Then the current branch is bug/issue-125-crash-on-reboot-start
```

```bash
test_shell_characters() {
    export STUB_ISSUE_LABELS=bug STUB_ISSUE_TITLE='Crash on $(reboot) start'
    branch 125; expect_eq "$(current)" bug/issue-125-crash-on-reboot-start
}
```

**A label outside the four is ignored**

```gherkin
Scenario: A label outside the four is ignored
  Given issue 123 has the labels add-targets and llama-cpp
  When create-issue-branch.sh 123 releases/release-1.2.0 runs
  Then the branch name starts with add-targets/
```

```bash
test_other_label_ignored() { export STUB_ISSUE_LABELS='add-targets llama-cpp'; branch; expect_eq "$(current)" "$NAME"; }
```

**A bug issue gets a bug branch**

```gherkin
Scenario: A bug issue gets a bug branch
  Given issue 123 has the label bug
  When create-issue-branch.sh 123 releases/release-1.2.0 runs
  Then the branch name starts with bug/
```

```bash
test_bug_branch() { export STUB_ISSUE_LABELS=bug; branch; [[ "$(current)" == bug/* ]] || fail "$(current)"; }
```

**An enhancement issue gets an enhancement branch**

```gherkin
Scenario: An enhancement issue gets an enhancement branch
  Given issue 123 has the label enhancement
  When create-issue-branch.sh 123 releases/release-1.2.0 runs
  Then the branch name starts with enhancement/
```

```bash
test_enhancement_branch() { export STUB_ISSUE_LABELS=enhancement; branch; [[ "$(current)" == enhancement/* ]] || fail "$(current)"; }
```

**An infrastructure issue gets an infrastructure branch**

```gherkin
Scenario: An infrastructure issue gets an infrastructure branch
  Given issue 123 has the label infrastructure
  When create-issue-branch.sh 123 releases/release-1.2.0 runs
  Then the branch name starts with infrastructure/
```

```bash
test_infrastructure_branch() { export STUB_ISSUE_LABELS=infrastructure; branch; [[ "$(current)" == infrastructure/* ]] || fail "$(current)"; }
```

**A word with no usable characters is dropped**

```gherkin
Scenario: A word with no usable characters is dropped
  Given issue 126 has the label bug and the title "Build fails - on arm"
  When create-issue-branch.sh 126 releases/release-1.2.0 runs
  Then the current branch is bug/issue-126-build-fails-on-arm
```

```bash
test_dropped_word() {
    export STUB_ISSUE_LABELS=bug STUB_ISSUE_TITLE='Build fails - on arm'
    branch 126; expect_eq "$(current)" bug/issue-126-build-fails-on-arm
}
```

**An issue that cannot be read stops the script**

```gherkin
Scenario: An issue that cannot be read stops the script
  Given gh issue view fails for issue 999
  When create-issue-branch.sh 999 releases/release-1.2.0 runs
  Then it exits 1 and no branch is created
```

```bash
test_unreadable_issue() { export STUB_GH_ISSUE_FAIL=1; branch 999; expect_no_branch; }
```

**An issue with none of the four labels stops the script**

```gherkin
Scenario: An issue with none of the four labels stops the script
  Given issue 123 has no labels
  When create-issue-branch.sh 123 releases/release-1.2.0 runs
  Then it exits 1 and no branch is created
```

```bash
test_no_label() { export STUB_ISSUE_LABELS=''; branch; expect_no_branch; }
```

**An issue with two of the four labels stops the script**

```gherkin
Scenario: An issue with two of the four labels stops the script
  Given issue 123 has the labels bug and add-targets
  When create-issue-branch.sh 123 releases/release-1.2.0 runs
  Then it exits 1 and no branch is created
```

```bash
test_two_of_four_labels() { export STUB_ISSUE_LABELS='bug add-targets'; branch; expect_no_branch; }
```

**A title with fewer than three words stops the script**

```gherkin
Scenario: A title with fewer than three words stops the script
  Given issue 123 has the label bug and the title "It crashes"
  When create-issue-branch.sh 123 releases/release-1.2.0 runs
  Then it exits 1 and no branch is created
```

```bash
test_short_title() { export STUB_ISSUE_LABELS=bug STUB_ISSUE_TITLE='It crashes'; branch; expect_no_branch; }
```

**A base branch missing from origin stops the script**

```gherkin
Scenario: A base branch missing from origin stops the script
  Given origin has no branch releases/release-9.9.9
  When create-issue-branch.sh 123 releases/release-9.9.9 runs
  Then it exits 1 and no branch is created
```

```bash
test_missing_base() { branch 123 releases/release-9.9.9; expect_no_branch; }
```

**A branch that exists locally stops the script**

```gherkin
Scenario: A branch that exists locally stops the script
  Given a local branch add-targets/issue-123-add-llama-cpp-v0-6-0 exists
  When create-issue-branch.sh 123 releases/release-1.2.0 runs for that issue
  Then it exits 1 and the current branch is unchanged
```

```bash
test_exists_locally() { git branch "$NAME"; branch; expect_status 1; expect_eq "$(current)" "$BASE"; }
```

**A branch that exists on origin stops the script**

```gherkin
Scenario: A branch that exists on origin stops the script
  Given origin has the branch add-targets/issue-123-add-llama-cpp-v0-6-0
  When create-issue-branch.sh 123 releases/release-1.2.0 runs for that issue
  Then it exits 1 and the current branch is unchanged
```

```bash
test_exists_on_origin() { git push -q origin "HEAD:refs/heads/$NAME"; branch; expect_status 1; expect_eq "$(current)" "$BASE"; }
```

- [ ] **Step 2: Verify red** — `bash tests/test_cicd_create_issue_branch.sh`, expected: all FAIL (script not found)
- [ ] **Step 3: Implement `read_issue_title` and `read_issue_labels`** in `.cicd/scripts/issue-lookup.sh`
- [ ] **Step 4: Implement `create-issue-branch.sh`.** Order: check arguments; read labels and title; build the name; `git fetch -q origin "+refs/heads/$base:refs/remotes/origin/$base"`; refuse a name that exists locally (`git show-ref`) or on origin (`git ls-remote --exit-code --heads`); `git switch -q --no-track -c "$name" "origin/$base"`; print the name.
- [ ] **Step 5: Verify green** — same command, expected: `=== 23 passed, 0 failed ===`
- [ ] **Step 6: Commit** the three files as "Add the issue branch script"

---

### Task 4: Upstream tags and the web UI bundle

**Files:**
- Create: `.cicd/scripts/llamacpp-upstream.sh`
- Test: `tests/test_cicd_llamacpp_upstream.sh`

**Interfaces:**
- Produces: `is_release_tag <s>` (status 0 for `^v[0-9]+\.[0-9]+\.[0-9]+$`); `resolve_release_commit <tag>` (prints the SHA, preferring the `^{}` line; status 1 if the query fails or the tag is unknown); `find_build_tag <sha>` (prints the highest `bNNNN` on that commit, matching either line form; status 1 if none or the query fails); `ui_bundle_resolves <bNNNN>` (status 0 only when `https://huggingface.co/buckets/ggml-org/llama-ui/resolve/<bNNNN>/dist.tar.gz.sha256` answers 302; no redirect following, 30 s limit). Both queries are `git ls-remote --tags "$UPSTREAM_URL" ...`; the file sets `UPSTREAM_URL`.

- [ ] **Step 1: Write the failing tests.** The file defines `SHA=d81235049384534c167caea52b85a694f6103d14` and `lib() { source "$CS/llamacpp-upstream.sh" || exit 1; }`.

**A vX.Y.Z tag is accepted**

```gherkin
Scenario: A vX.Y.Z tag is accepted
  Given the string v0.6.0
  When is_release_tag checks it
  Then it succeeds
```

```bash
test_release_tag_accepted() { lib; is_release_tag v0.6.0 || fail rejected; }
```

**A path is not a release tag**

```gherkin
Scenario: A path is not a release tag
  Given the string ../v0.6.0
  When is_release_tag checks it
  Then it fails
```

```bash
test_path_rejected() { lib; ! is_release_tag ../v0.6.0 || fail accepted; }
```

**An annotated release tag resolves to its commit**

```gherkin
Scenario: An annotated release tag resolves to its commit
  Given v0.6.0 has a ^{} line
  When resolve_release_commit v0.6.0 runs
  Then it prints the SHA of the ^{} line
```

```bash
test_annotated_release() { lib; expect_eq "$(resolve_release_commit v0.6.0)" "$SHA"; }
```

**A lightweight release tag resolves**

```gherkin
Scenario: A lightweight release tag resolves
  Given v0.6.0 has no ^{} line
  When resolve_release_commit v0.6.0 runs
  Then it prints the SHA of the tag line
```

```bash
test_lightweight_release() {
    lib; printf '%s\trefs/tags/v0.6.0\n' "$SHA" > "$STUB_TAGS_FILE"
    expect_eq "$(resolve_release_commit v0.6.0)" "$SHA"
}
```

**An unknown release tag does not resolve**

```gherkin
Scenario: An unknown release tag does not resolve
  Given upstream has no tag v9.9.9
  When resolve_release_commit v9.9.9 runs
  Then it fails
```

```bash
test_unknown_release() { lib; ! resolve_release_commit v9.9.9 || fail resolved; }
```

**A failed query does not resolve**

```gherkin
Scenario: A failed query does not resolve
  Given git ls-remote fails
  When resolve_release_commit v0.6.0 runs
  Then it fails
```

```bash
test_resolve_query_failure() { lib; export STUB_LSREMOTE_FAIL=1; ! resolve_release_commit v0.6.0 || fail resolved; }
```

**The build tag on the commit is found**

```gherkin
Scenario: The build tag on the commit is found
  Given the commit carries only b11429
  When find_build_tag runs
  Then it prints b11429
```

```bash
test_one_build_tag() { lib; expect_eq "$(find_build_tag "$SHA")" b11429; }
```

**Several build tags give the highest number**

```gherkin
Scenario: Several build tags give the highest number
  Given the commit carries b9999 and b11429
  When find_build_tag runs
  Then it prints b11429
```

```bash
test_highest_build_tag() { lib; printf '%s\trefs/tags/b9999\n' "$SHA" >> "$STUB_TAGS_FILE"; expect_eq "$(find_build_tag "$SHA")" b11429; }
```

**An annotated build tag is found**

```gherkin
Scenario: An annotated build tag is found
  Given b12000 is annotated and its ^{} line names the commit
  When find_build_tag runs
  Then it prints b12000
```

```bash
test_annotated_build_tag() {
    lib; printf '%s\trefs/tags/b12000\n%s\trefs/tags/b12000^{}\n' 2222222222222222222222222222222222222222 "$SHA" >> "$STUB_TAGS_FILE"
    expect_eq "$(find_build_tag "$SHA")" b12000
}
```

**A commit with no build tag finds none**

```gherkin
Scenario: A commit with no build tag finds none
  Given no bNNNN tag names the commit
  When find_build_tag runs
  Then it fails
```

```bash
test_no_build_tag() { lib; ! find_build_tag 3333333333333333333333333333333333333333 || fail found; }
```

**A 302 answer resolves the bundle**

```gherkin
Scenario: A 302 answer resolves the bundle
  Given the bundle URL answers 302
  When ui_bundle_resolves b11429 runs
  Then it succeeds
```

```bash
test_bundle_302() { lib; ui_bundle_resolves b11429 || fail rejected; grep -qF 'resolve/b11429/dist.tar.gz.sha256' "$LOG/curl" || fail url; }
```

**Another answer does not resolve the bundle**

```gherkin
Scenario: Another answer does not resolve the bundle
  Given the bundle URL answers 404
  When ui_bundle_resolves b11429 runs
  Then it fails
```

```bash
test_bundle_404() { lib; export STUB_CURL_CODE=404; ! ui_bundle_resolves b11429 || fail accepted; }
```

- [ ] **Step 2: Verify red** — `bash tests/test_cicd_llamacpp_upstream.sh`, expected: all FAIL (no such file)
- [ ] **Step 3: Implement the four functions** in `.cicd/scripts/llamacpp-upstream.sh`; the bundle check is `curl -s -o /dev/null -w '%{http_code}' --max-time 30 <url>`
- [ ] **Step 4: Verify green** — same command, expected: `=== 12 passed, 0 failed ===`
- [ ] **Step 5: Commit** both files as "Add llama.cpp upstream tag and web UI bundle lookups"

---

### Task 5: Previous version, port and file contents

**Files:**
- Create: `.cicd/scripts/llamacpp-version-file.sh`
- Test: `tests/test_cicd_llamacpp_version_file.sh`

**Interfaces:**
- Produces: `find_previous_version <conf-dir> <tag>` (prints the path of the `llamacpp-vX.Y.Z.env` with the highest version below `<tag>`, by `sort -V`; status 1 if none); `read_port <file>` (prints the `LLAMA_ARG_PORT` value without CR; status 1 if absent); `render_version_file <tag> <issue> <date> <port> <sha> <bNNNN>` (prints the spec's template, "Writing the version file", with those values and the first eight characters of `<sha>`).

- [ ] **Step 1: Write the failing tests.** The file defines:

```bash
lib() { source "$CS/llamacpp-version-file.sh" || exit 1; }
conf_with() { printf 'LLAMA_ARG_PORT=%s\n' "$2" > "$REPO/conf/llamacpp-$1.env"; }
previous() { basename "$(find_previous_version "$REPO/conf" "$1")"; }
```

**The nearest lower version is chosen**

```gherkin
Scenario: The nearest lower version is chosen
  Given version files v0.5.0 and v1.1.1
  When find_previous_version runs for v0.6.0
  Then it prints the v0.5.0 file
```

```bash
test_nearest_lower() { lib; conf_with v1.1.1 9000; expect_eq "$(previous v0.6.0)" llamacpp-v0.5.0.env; }
```

**Version order is numeric**

```gherkin
Scenario: Version order is numeric
  Given version files v0.9.0 and v0.10.0
  When find_previous_version runs for v0.11.0
  Then it prints the v0.10.0 file
```

```bash
test_numeric_order() { lib; conf_with v0.9.0 1; conf_with v0.10.0 2; expect_eq "$(previous v0.11.0)" llamacpp-v0.10.0.env; }
```

**No version files gives no previous version**

```gherkin
Scenario: No version files gives no previous version
  Given conf/ holds no llamacpp file
  When find_previous_version runs for v0.6.0
  Then it fails
```

```bash
test_no_version_files() { lib; rm "$REPO"/conf/llamacpp-*.env; ! find_previous_version "$REPO/conf" v0.6.0 || fail found; }
```

**The port is read**

```gherkin
Scenario: The port is read
  Given a file with LLAMA_ARG_PORT=8080
  When read_port reads it
  Then it prints 8080
```

```bash
test_port_read() { lib; conf_with v0.1.0 8080; expect_eq "$(read_port "$REPO/conf/llamacpp-v0.1.0.env")" 8080; }
```

**A file without a port gives none**

```gherkin
Scenario: A file without a port gives none
  Given a file with no LLAMA_ARG_PORT line
  When read_port reads it
  Then it fails
```

```bash
test_port_absent() { lib; echo X=1 > "$LOG/f"; ! read_port "$LOG/f" || fail read; }
```

**A CRLF file gives a clean port**

```gherkin
Scenario: A CRLF file gives a clean port
  Given a file with the line LLAMA_ARG_PORT=8080 ending in CRLF
  When read_port reads it
  Then it prints 8080 with no carriage return
```

```bash
test_port_crlf() { lib; printf 'LLAMA_ARG_PORT=8080\r\n' > "$LOG/f"; expect_eq "$(read_port "$LOG/f")" 8080; }
```

**The version file matches the template**

```gherkin
Scenario: The version file matches the template
  Given upstream v0.6.0 is commit d8123504 with tag b11429
  And the UTC date is 2026-12-09
  And conf/llamacpp-v0.5.0.env sets LLAMA_ARG_PORT=8080
  When add-llamacpp-version.sh v0.6.0 123 runs
  Then conf/llamacpp-v0.6.0.env equals the template above
```

This task proves it at the function; Task 6 proves it end to end.

```bash
test_rendered_template() {
    lib
    render_version_file v0.6.0 123 2026-12-09 8080 d81235049384534c167caea52b85a694f6103d14 b11429 > "$LOG/rendered"
    diff -u - "$LOG/rendered" <<'EOF' || fail differs
# llama.cpp version axis: tag v0.6.0.
#
# Owned here: the llama.cpp tag the source checkout is fetched at, and any
# build variable that exists only because this version needs it. A new
# llama.cpp release adds a file beside this one. Every such file must set
# HF_UI_VERSION to the bNNNN build tag on its release commit, which
# tests/test_build_args.sh enforces. Keys another axis owns belong
# in that axis's file, and a key here reaches the build only when it is an axis
# key or Dockerfile.rocm declares a matching ARG, so a typo cannot silently do
# nothing.
#
# Created: 2026-12-09
# Backing issue: #123

LLAMA_CPP_VERSION=v0.6.0

# The port this image serves on. llama-server reads LLAMA_ARG_PORT as its
# --port. build-rocm.sh passes this value to the build as --build-arg.
LLAMA_ARG_PORT=8080

# The bNNNN build tag on this release's commit (v0.6.0 is commit d8123504,
# tagged b11429). The web UI bundle is fetched by this tag; a shallow clone has
# no commit count to derive it from. build-rocm.sh passes this value to the
# build as --build-arg.
HF_UI_VERSION=b11429
EOF
}
```

- [ ] **Step 2: Verify red** — `bash tests/test_cicd_llamacpp_version_file.sh`, expected: all FAIL (no such file)
- [ ] **Step 3: Implement the three functions** in `.cicd/scripts/llamacpp-version-file.sh`
- [ ] **Step 4: Verify green** — same command, expected: `=== 7 passed, 0 failed ===`
- [ ] **Step 5: Commit** both files as "Add llama.cpp version file rendering"

---

### Task 6: add-llamacpp-version.sh

**Files:**
- Create: `.cicd/scripts/version-commit.sh`, `.cicd/scripts/add-llamacpp-version.sh`
- Test: `tests/test_cicd_add_llamacpp_version.sh`

**Interfaces:**
- Consumes: Task 1, 4 and 5 functions; `scripts/release_manifest_tool.sh --list llama-cpp` and `--add llama-cpp <stem>`.
- Produces: `commit_version_addition <tag> <issue> <version-file> <manifest>` (`git add` both, then `git commit -q` of those two paths only, subject `Add llama.cpp <tag> support`, body `Refs #<issue>`); `discard_version_addition <version-file> <manifest>`:

```bash
discard_version_addition() {
    git reset -q -- "$1" "$2"
    git checkout -q -- "$2"
    git clean -fq -- "$1"   # removes the file only while it is uncommitted
}
```

- [ ] **Step 1: Write the failing tests**

The file defines:

```bash
VF=conf/llamacpp-v0.6.0.env
add() { run "$CS/add-llamacpp-version.sh" "${1:-v0.6.0}" "${2:-123}"; }
key() { grep "^$1=" "$REPO/$VF" | cut -d= -f2; }
listed() { "$REPO/scripts/release_manifest_tool.sh" --list llama-cpp | paste -sd' '; }
expect_failed() { expect_status 1; expect_clean_failure; }
```

**add-llamacpp-version.sh without an issue number is a usage error**

```gherkin
Scenario: add-llamacpp-version.sh without an issue number is a usage error
  Given a repository with a clean manifest
  When add-llamacpp-version.sh v0.6.0 runs
  Then it exits 2 with usage on stderr
```

```bash
test_no_issue() { run "$CS/add-llamacpp-version.sh" v0.6.0; expect_status 2; expect_stderr Usage; }
```

**add-llamacpp-version.sh without any argument is a usage error**

```gherkin
Scenario: add-llamacpp-version.sh without any argument is a usage error
  Given a repository with a clean manifest
  When add-llamacpp-version.sh runs with no arguments
  Then it exits 2 with usage on stderr
```

```bash
test_no_arguments() { run "$CS/add-llamacpp-version.sh"; expect_status 2; expect_stderr Usage; }
```

**add-llamacpp-version.sh rejects a non-numeric issue number**

```gherkin
Scenario: add-llamacpp-version.sh rejects a non-numeric issue number
  Given a repository with a clean manifest
  When add-llamacpp-version.sh v0.6.0 abc runs
  Then it exits 2 with usage on stderr
```

```bash
test_non_numeric() { add v0.6.0 abc; expect_status 2; expect_stderr Usage; }
```

**A usage error calls nothing**

```gherkin
Scenario: A usage error calls nothing
  Given stubbed gh and git ls-remote that record their calls
  When add-llamacpp-version.sh v0.6.0 runs
  Then neither stub records a call
```

```bash
test_usage_error_calls_nothing() { run "$CS/add-llamacpp-version.sh" v0.6.0; expect_absent "$LOG/gh"; expect_absent "$LOG/upstream-git"; }
```

**A malformed release tag stops the script**

```gherkin
Scenario: A malformed release tag stops the script
  Given the release tag argument is "../v0.6.0"
  When add-llamacpp-version.sh "../v0.6.0" 123 runs
  Then it exits 2 and no file is written
```

```bash
test_malformed_tag() { add ../v0.6.0; expect_status 2; expect_clean_failure; }
```

**The bNNNN tag on the release commit is pinned**

```gherkin
Scenario: The bNNNN tag on the release commit is pinned
  Given upstream v0.6.0 resolves to commit d8123504, which carries only b11429
  When add-llamacpp-version.sh v0.6.0 123 runs
  Then the version file contains HF_UI_VERSION=b11429
```

```bash
test_build_tag_pinned() { add; expect_status 0; expect_eq "$(key HF_UI_VERSION)" b11429; }
```

**A tag without a peeled ref is still resolved**

```gherkin
Scenario: A tag without a peeled ref is still resolved
  Given upstream lists v0.6.0 with no ^{} line, pointing at a commit that carries b11429
  When add-llamacpp-version.sh v0.6.0 123 runs
  Then the version file contains HF_UI_VERSION=b11429
```

```bash
test_lightweight_tag() { sed -i '/v0.6.0^{}/d;s/^69ecae[0-9a-f]*/d81235049384534c167caea52b85a694f6103d14/' "$STUB_TAGS_FILE"; add; expect_eq "$(key HF_UI_VERSION)" b11429; }
```

**The highest of several build tags wins**

```gherkin
Scenario: The highest of several build tags wins
  Given the release commit carries b9999 and b11429
  When add-llamacpp-version.sh v0.6.0 123 runs
  Then the version file contains HF_UI_VERSION=b11429
```

```bash
test_highest_tag() { printf 'd81235049384534c167caea52b85a694f6103d14\trefs/tags/b9999\n' >> "$STUB_TAGS_FILE"; add; expect_eq "$(key HF_UI_VERSION)" b11429; }
```

**llama.cpp is not cloned**

```gherkin
Scenario: llama.cpp is not cloned
  Given a stubbed git that records its llama.cpp commands
  When add-llamacpp-version.sh v0.6.0 123 succeeds
  Then the only upstream command recorded is ls-remote
```

```bash
test_no_clone() { add; expect_status 0; expect_eq "$(awk '{print $1}' "$LOG/upstream-git" | sort -u)" ls-remote; }
```

**A bundle that answers 302 passes the check**

```gherkin
Scenario: A bundle that answers 302 passes the check
  Given the bundle URL for b11429 answers 302
  When add-llamacpp-version.sh v0.6.0 123 runs
  Then it exits 0
```

```bash
test_bundle_passes() { add; expect_status 0; }
```

**The redirect is not followed**

```gherkin
Scenario: The redirect is not followed
  Given the bundle URL for b11429 answers 302 to a URL that answers 404
  When add-llamacpp-version.sh v0.6.0 123 runs
  Then it exits 0
```

The `curl` stub answers 404 whenever it is asked to follow.

```bash
test_redirect_not_followed() { add; expect_status 0; }
```

**A bundle that does not answer 302 stops the script**

```gherkin
Scenario: A bundle that does not answer 302 stops the script
  Given the bundle URL for b11429 answers 404
  When add-llamacpp-version.sh v0.6.0 123 runs
  Then it exits 1 with b11429 named on stderr
```

```bash
test_bundle_404() { export STUB_CURL_CODE=404; add; expect_failed; expect_stderr b11429; }
```

**A bundle request with no response stops the script**

```gherkin
Scenario: A bundle request with no response stops the script
  Given the request for the bundle URL times out
  When add-llamacpp-version.sh v0.6.0 123 runs
  Then it exits 1 and no file is written
```

```bash
test_bundle_timeout() { export STUB_CURL_TIMEOUT=1; add; expect_failed; }
```

**A release tag unknown upstream stops the script**

```gherkin
Scenario: A release tag unknown upstream stops the script
  Given upstream has no tag v9.9.9
  When add-llamacpp-version.sh v9.9.9 123 runs
  Then it exits 1 with v9.9.9 named on stderr
```

```bash
test_unknown_tag() { add v9.9.9; expect_failed; expect_stderr v9.9.9; }
```

**A failed upstream query stops the script**

```gherkin
Scenario: A failed upstream query stops the script
  Given git ls-remote cannot reach upstream
  When add-llamacpp-version.sh v0.6.0 123 runs
  Then it exits 1 and no file is written
```

```bash
test_query_failure() { export STUB_LSREMOTE_FAIL=1; add; expect_failed; }
```

**A release commit with no build tag stops the script**

```gherkin
Scenario: A release commit with no build tag stops the script
  Given the release commit carries no bNNNN tag
  When add-llamacpp-version.sh v0.6.0 123 runs
  Then it exits 1 and no file is written
```

```bash
test_no_build_tag() { sed -i '/b11429/d' "$STUB_TAGS_FILE"; add; expect_failed; }
```

**The version file matches the template**

```gherkin
Scenario: The version file matches the template
  Given upstream v0.6.0 is commit d8123504 with tag b11429
  And the UTC date is 2026-12-09
  And conf/llamacpp-v0.5.0.env sets LLAMA_ARG_PORT=8080
  When add-llamacpp-version.sh v0.6.0 123 runs
  Then conf/llamacpp-v0.6.0.env equals the template above
```

```bash
test_file_matches_template() {
    add; expect_status 0
    ( source "$CS/llamacpp-version-file.sh"
      render_version_file v0.6.0 123 2026-12-09 8080 d81235049384534c167caea52b85a694f6103d14 b11429 ) | diff -u - "$VF" || fail differs
}
```

**The port comes from the nearest lower version**

```gherkin
Scenario: The port comes from the nearest lower version
  Given version files v0.5.0 with port 8080 and v1.1.1 with port 9000
  When add-llamacpp-version.sh v0.6.0 123 runs
  Then conf/llamacpp-v0.6.0.env sets LLAMA_ARG_PORT=8080
```

Each of these port tests commits its fixture files first.

```bash
test_port_nearest_lower() { echo LLAMA_ARG_PORT=9000 > conf/llamacpp-v1.1.1.env; git add conf; git commit -qm f; add; expect_eq "$(key LLAMA_ARG_PORT)" 8080; }
```

**Versions compare as numbers**

```gherkin
Scenario: Versions compare as numbers
  Given version files v0.9.0 with port 9000 and v0.10.0 with port 8080
  When add-llamacpp-version.sh v0.11.0 123 runs
  Then conf/llamacpp-v0.11.0.env sets LLAMA_ARG_PORT=8080
```

```bash
test_port_numeric_order() {
    echo LLAMA_ARG_PORT=9000 > conf/llamacpp-v0.9.0.env; echo LLAMA_ARG_PORT=8080 > conf/llamacpp-v0.10.0.env
    git add conf; git commit -qm f
    printf '4444444444444444444444444444444444444444\trefs/tags/v0.11.0\n4444444444444444444444444444444444444444\trefs/tags/b12000\n' >> "$STUB_TAGS_FILE"
    add v0.11.0; expect_status 0; grep -qx LLAMA_ARG_PORT=8080 conf/llamacpp-v0.11.0.env || fail port
}
```

**No lower version file stops the script**

```gherkin
Scenario: No lower version file stops the script
  Given conf/ holds no llamacpp file with a version below v0.6.0
  When add-llamacpp-version.sh v0.6.0 123 runs
  Then it exits 1 and no file is written
```

```bash
test_no_lower_version() { git rm -q conf/llamacpp-v0.5.0.env; git commit -qm f; add; expect_failed; }
```

**A lower version file without a port stops the script**

```gherkin
Scenario: A lower version file without a port stops the script
  Given the nearest lower version file has no LLAMA_ARG_PORT line
  When add-llamacpp-version.sh v0.6.0 123 runs
  Then it exits 1 and no file is written
```

```bash
test_lower_without_port() { sed -i '/^LLAMA_ARG_PORT=/d' conf/llamacpp-v0.5.0.env; git commit -qam f; add; expect_failed; }
```

**The new version is listed in the manifest**

```gherkin
Scenario: The new version is listed in the manifest
  Given the llama-cpp list holds only llamacpp-v0.5.0
  When add-llamacpp-version.sh v0.6.0 123 succeeds
  Then the llama-cpp list holds llamacpp-v0.5.0 then llamacpp-v0.6.0
```

```bash
test_listed() { add; expect_eq "$(listed)" 'llamacpp-v0.5.0 llamacpp-v0.6.0'; }
```

**Both files are in one commit**

```gherkin
Scenario: Both files are in one commit
  Given the current branch has HEAD at commit C
  When add-llamacpp-version.sh v0.6.0 123 succeeds
  Then there is exactly one commit after C, changing the version file and the manifest
```

```bash
test_one_commit() {
    local c; c="$(git rev-parse HEAD)"; add
    expect_eq "$(git rev-list --count "$c"..HEAD)" 1
    expect_eq "$(git diff --name-only "$c" HEAD | paste -sd' ')" "build-conf/project-release.yaml $VF"
}
```

**The commit subject names the version**

```gherkin
Scenario: The commit subject names the version
  Given a repository with a clean manifest
  When add-llamacpp-version.sh v0.6.0 123 succeeds
  Then the commit subject is "Add llama.cpp v0.6.0 support"
```

```bash
test_commit_subject() { add; expect_eq "$(git log -1 --format=%s)" 'Add llama.cpp v0.6.0 support'; }
```

**The commit body names the issue**

```gherkin
Scenario: The commit body names the issue
  Given a repository with a clean manifest
  When add-llamacpp-version.sh v0.6.0 123 succeeds
  Then the commit body is "Refs #123"
```

```bash
test_commit_body() { add; expect_eq "$(git log -1 --format=%b)" 'Refs #123'; }
```

**Unrelated staged changes stay out of the commit**

```gherkin
Scenario: Unrelated staged changes stay out of the commit
  Given README.md has a staged change
  When add-llamacpp-version.sh v0.6.0 123 succeeds
  Then README.md is still staged and is not in the new commit
```

```bash
test_unrelated_staged() {
    echo change >> README.md; git add README.md; add; expect_status 0
    expect_eq "$(git diff --cached --name-only)" README.md
}
```

**The version file path is the last line of stdout**

```gherkin
Scenario: The version file path is the last line of stdout
  Given a repository with a clean manifest
  When add-llamacpp-version.sh v0.6.0 123 succeeds
  Then the last line of stdout is conf/llamacpp-v0.6.0.env
```

```bash
test_prints_path() { add; expect_eq "$(tail -n1 "$LOG/out")" "$VF"; }
```

**A failed commit leaves no trace**

```gherkin
Scenario: A failed commit leaves no trace
  Given a pre-commit hook that rejects every commit
  When add-llamacpp-version.sh v0.6.0 123 runs
  Then it exits 1, the manifest is unchanged and conf/llamacpp-v0.6.0.env does not exist
```

```bash
test_failed_commit() { printf '#!/bin/sh\nexit 1\n' > .git/hooks/pre-commit; chmod +x .git/hooks/pre-commit; add; expect_failed; }
```

**A failed manifest update leaves no trace**

```gherkin
Scenario: A failed manifest update leaves no trace
  Given release_manifest_tool.sh --add fails
  When add-llamacpp-version.sh v0.6.0 123 runs
  Then it exits 1, the manifest is unchanged and conf/llamacpp-v0.6.0.env does not exist
```

```bash
test_failed_manifest_update() {
    printf '#!/bin/sh\n[ "$1" = --list ] && exit 0\nexit 1\n' > scripts/release_manifest_tool.sh
    git commit -qam f; add; expect_failed
}
```

**An existing version file stops the script**

```gherkin
Scenario: An existing version file stops the script
  Given conf/llamacpp-v0.6.0.env exists
  When add-llamacpp-version.sh v0.6.0 123 runs
  Then it exits 1 and that file is unchanged
```

```bash
test_existing_file() { echo keep > "$VF"; add; expect_status 1; expect_eq "$(cat "$VF")" keep; }
```

**A version already in the manifest stops the script**

```gherkin
Scenario: A version already in the manifest stops the script
  Given the llama-cpp list already holds llamacpp-v0.6.0
  When add-llamacpp-version.sh v0.6.0 123 runs
  Then it exits 1 and no file is written
```

```bash
test_already_listed() { sed -i 's/- llamacpp-v0.5.0/&\n    - llamacpp-v0.6.0/' "$MANIFEST"; git commit -qam f; add; expect_status 1; expect_absent "$VF"; }
```

**Uncommitted manifest changes stop the script**

```gherkin
Scenario: Uncommitted manifest changes stop the script
  Given build-conf/project-release.yaml has an uncommitted change
  When add-llamacpp-version.sh v0.6.0 123 runs
  Then it exits 1 and the manifest keeps that change only
```

```bash
test_dirty_manifest() {
    echo '# local' >> "$MANIFEST"; local before; before="$(cat "$MANIFEST")"
    add; expect_status 1; expect_eq "$(cat "$MANIFEST")" "$before"; expect_absent "$VF"
}
```

**A script run from another directory acts on its own repository**

```gherkin
Scenario: A script run from another directory acts on its own repository
  Given the current directory is outside the repository
  When add-llamacpp-version.sh v0.6.0 123 runs by its full path
  Then the repository holding the script gains the version file
```

```bash
test_other_directory() { cd "$FIXTURE"; add; expect_status 0; [ -f "$REPO/$VF" ] || fail missing; }
```

**A run killed part-way leaves no trace**

```gherkin
Scenario: A run killed part-way leaves no trace
  Given the script receives SIGTERM just after the manifest is updated
  When add-llamacpp-version.sh v0.6.0 123 runs
  Then the manifest is unchanged and conf/llamacpp-v0.6.0.env does not exist
```

```bash
test_killed_part_way() {
    mv scripts/release_manifest_tool.sh scripts/real_tool.sh
    printf '#!/bin/bash\nif [ "$1" = --add ]; then "$(dirname "$0")/real_tool.sh" "$@"; kill -TERM "$PPID"; else exec "$(dirname "$0")/real_tool.sh" "$@"; fi\n' > scripts/release_manifest_tool.sh
    chmod +x scripts/release_manifest_tool.sh
    git add scripts; git commit -qm f
    add; [ "$STATUS" -ne 0 ] || fail "exit 0"; expect_clean_failure
}
```

- [ ] **Step 2: Verify red** — `bash tests/test_cicd_add_llamacpp_version.sh`, expected: FAIL (script not found). Tests that only assert absence may pass; every test expecting status 0, 1 or 2 fails.
- [ ] **Step 3: Implement `.cicd/scripts/version-commit.sh`**
- [ ] **Step 4: Implement `add-llamacpp-version.sh`.** Order: check arguments and `is_release_tag`; refuse an existing version file, a manifest with `git status --porcelain` output, or a listed stem; previous version and port; commit, build tag and bundle; set `trap 'discard_version_addition ...' EXIT` and `trap 'exit 1' INT TERM`; write the file (date from `date -u +%F`); `--add`; commit; `trap - EXIT`; print the relative path. A failed check names the release or build tag in its message.
- [ ] **Step 5: Verify green** — same command, expected: `=== 34 passed, 0 failed ===`
- [ ] **Step 6: Run `bash tests/test_build_args.sh`** — expected: `0 failed` (the `bNNNN` format check issue #52 names)
- [ ] **Step 7: Commit** the three files as "Add the llama.cpp version addition script"

---

### Task 7: open-issue-pr.sh

**Files:**
- Create: `.cicd/scripts/open-issue-pr.sh`
- Test: `tests/test_cicd_open_issue_pr.sh`

**Interfaces:**
- Consumes: `script-args.sh`, `read_issue_title <n>`.
- Produces: `open-issue-pr.sh <issue-number> <base-branch>`.

- [ ] **Step 1: Write the failing tests**

The file defines:

```bash
NAME=add-targets/issue-123-add-llama-cpp-v0-6-0
on_issue_branch() { git switch -q -c "$NAME"; git commit -q --allow-empty -m work; }
pr() { run "$CS/open-issue-pr.sh" "${1:-123}" "${2:-$BASE}"; }
ready() { on_issue_branch; pr "$@"; }
expect_nothing_pushed() { expect_status 1; ! git -C "$ORIGIN" rev-parse -q --verify "refs/heads/$NAME" || fail pushed; expect_absent "$LOG/pr--head"; }
```

**open-issue-pr.sh without a base branch is a usage error**

```gherkin
Scenario: open-issue-pr.sh without a base branch is a usage error
  Given a repository on an issue branch
  When open-issue-pr.sh 123 runs
  Then it exits 2 with usage on stderr
```

```bash
test_no_base() { on_issue_branch; run "$CS/open-issue-pr.sh" 123; expect_status 2; expect_stderr Usage; }
```

**open-issue-pr.sh without any argument is a usage error**

```gherkin
Scenario: open-issue-pr.sh without any argument is a usage error
  Given a repository on an issue branch
  When open-issue-pr.sh runs with no arguments
  Then it exits 2 with usage on stderr
```

```bash
test_no_arguments() { on_issue_branch; run "$CS/open-issue-pr.sh"; expect_status 2; expect_stderr Usage; }
```

**open-issue-pr.sh rejects a non-numeric issue number**

```gherkin
Scenario: open-issue-pr.sh rejects a non-numeric issue number
  Given a repository on an issue branch
  When open-issue-pr.sh abc releases/release-1.2.0 runs
  Then it exits 2 with usage on stderr
```

```bash
test_non_numeric() { ready abc; expect_status 2; expect_stderr Usage; }
```

**A script completes with no terminal input**

```gherkin
Scenario: A script completes with no terminal input
  Given standard input is closed
  When open-issue-pr.sh 123 releases/release-1.2.0 runs on a ready issue branch
  Then it exits 0
```

`run` closes standard input.

```bash
test_no_terminal() { ready; expect_status 0; }
```

**The current branch is pushed**

```gherkin
Scenario: The current branch is pushed
  Given the current branch is an issue branch with one new commit
  When open-issue-pr.sh 123 releases/release-1.2.0 runs
  Then origin has that branch at the same commit
```

```bash
test_pushed() { ready; expect_eq "$(git -C "$ORIGIN" rev-parse "$NAME")" "$(git rev-parse HEAD)"; }
```

**The pull request head is the current branch**

```gherkin
Scenario: The pull request head is the current branch
  Given the current branch is add-targets/issue-123-add-llama-cpp-v0-6-0
  When open-issue-pr.sh 123 releases/release-1.2.0 runs
  Then gh pr create receives that branch as head
```

```bash
test_head() { ready; expect_eq "$(cat "$LOG/pr--head")" "$NAME"; }
```

**The pull request base is the given branch**

```gherkin
Scenario: The pull request base is the given branch
  Given an issue branch with one new commit
  When open-issue-pr.sh 123 releases/release-1.2.0 runs
  Then gh pr create receives releases/release-1.2.0 as base
```

```bash
test_base() { ready; expect_eq "$(cat "$LOG/pr--base")" "$BASE"; }
```

**The pull request takes the issue title**

```gherkin
Scenario: The pull request takes the issue title
  Given issue 123 has the title "[Add llama.cpp]: v0.6.0"
  When open-issue-pr.sh 123 releases/release-1.2.0 runs
  Then gh pr create receives that title
```

```bash
test_title() { ready; expect_eq "$(cat "$LOG/pr--title")" '[Add llama.cpp]: v0.6.0'; }
```

**The pull request body names the issue**

```gherkin
Scenario: The pull request body names the issue
  Given a readable issue 123
  When open-issue-pr.sh 123 releases/release-1.2.0 runs
  Then gh pr create receives the body "Refs #123"
```

```bash
test_body() { ready; expect_eq "$(cat "$LOG/pr--body")" 'Refs #123'; }
```

**Shell characters in a title are not evaluated**

```gherkin
Scenario: Shell characters in a title are not evaluated
  Given issue 125 has the title "Crash on $(reboot) start"
  When open-issue-pr.sh 125 releases/release-1.2.0 runs
  Then gh pr create receives that title unchanged
```

```bash
test_shell_title() { export STUB_ISSUE_TITLE='Crash on $(reboot) start'; ready 125; expect_eq "$(cat "$LOG/pr--title")" 'Crash on $(reboot) start'; }
```

**The pull request URL is the last line of stdout**

```gherkin
Scenario: The pull request URL is the last line of stdout
  Given gh pr create prints a pull request URL
  When open-issue-pr.sh 123 releases/release-1.2.0 succeeds
  Then the last line of stdout is that URL
```

```bash
test_prints_url() { ready; expect_eq "$(tail -n1 "$LOG/out")" "$STUB_PR_URL"; }
```

**A detached HEAD stops the script**

```gherkin
Scenario: A detached HEAD stops the script
  Given no branch is checked out
  When open-issue-pr.sh 123 releases/release-1.2.0 runs
  Then it exits 1 and nothing is pushed
```

```bash
test_detached() { on_issue_branch; git switch -q --detach; pr; expect_nothing_pushed; }
```

**Running on the base branch stops the script**

```gherkin
Scenario: Running on the base branch stops the script
  Given the current branch is releases/release-1.2.0
  When open-issue-pr.sh 123 releases/release-1.2.0 runs
  Then it exits 1 and nothing is pushed
```

```bash
test_on_base() { git commit -q --allow-empty -m work; local c; c="$(git -C "$ORIGIN" rev-parse "$BASE")"; pr; expect_status 1; expect_eq "$(git -C "$ORIGIN" rev-parse "$BASE")" "$c"; }
```

**A branch with no new commits stops the script**

```gherkin
Scenario: A branch with no new commits stops the script
  Given the current branch has no commits beyond origin's releases/release-1.2.0
  When open-issue-pr.sh 123 releases/release-1.2.0 runs
  Then it exits 1 and nothing is pushed
```

```bash
test_no_commits() { git switch -q -c "$NAME"; pr; expect_nothing_pushed; }
```

**A missing base branch stops the pull request script**

```gherkin
Scenario: A missing base branch stops the pull request script
  Given origin has no branch releases/release-9.9.9
  When open-issue-pr.sh 123 releases/release-9.9.9 runs
  Then it exits 1 and nothing is pushed
```

```bash
test_missing_base() { ready 123 releases/release-9.9.9; expect_nothing_pushed; }
```

**An unreadable issue stops the pull request script**

```gherkin
Scenario: An unreadable issue stops the pull request script
  Given gh issue view fails for issue 999
  When open-issue-pr.sh 999 releases/release-1.2.0 runs
  Then it exits 1 and nothing is pushed
```

```bash
test_unreadable_issue() { export STUB_GH_ISSUE_FAIL=1; ready 999; expect_nothing_pushed; }
```

**A failed push opens no pull request**

```gherkin
Scenario: A failed push opens no pull request
  Given origin rejects the push
  When open-issue-pr.sh 123 releases/release-1.2.0 runs
  Then it exits 1 and gh pr create is not called
```

```bash
test_failed_push() { printf '#!/bin/sh\nexit 1\n' > "$ORIGIN/hooks/pre-receive"; chmod +x "$ORIGIN/hooks/pre-receive"; ready; expect_nothing_pushed; }
```

**A failed pull request creation is reported**

```gherkin
Scenario: A failed pull request creation is reported
  Given gh pr create fails
  When open-issue-pr.sh 123 releases/release-1.2.0 runs
  Then it exits 1
```

```bash
test_failed_creation() { export STUB_GH_PR_FAIL=1; ready; expect_status 1; }
```

**A pushed branch stays pushed**

```gherkin
Scenario: A pushed branch stays pushed
  Given gh pr create fails after the push
  When open-issue-pr.sh 123 releases/release-1.2.0 runs
  Then origin still has the branch
```

```bash
test_stays_pushed() { export STUB_GH_PR_FAIL=1; ready; git -C "$ORIGIN" rev-parse -q --verify "refs/heads/$NAME" > /dev/null || fail gone; }
```

- [ ] **Step 2: Verify red** — `bash tests/test_cicd_open_issue_pr.sh`, expected: FAIL (script not found)
- [ ] **Step 3: Implement `open-issue-pr.sh`.** Order: check arguments; `git symbolic-ref --quiet --short HEAD`; refuse the base branch; fetch the base as Task 3 does; require `git rev-list --count "origin/$base..HEAD"` above 0; read the title; `git push -q -u origin "$branch"`; `gh pr create` as in Global Constraints with body `Refs #<n>`.
- [ ] **Step 4: Verify green** — same command, expected: `=== 19 passed, 0 failed ===`
- [ ] **Step 5: Run every suite** — `for t in tests/test_*.sh; do bash "$t" || echo "FAILED $t"; done`, expected: no `FAILED` line. A suite that needs Docker or a GPU and cannot run here is reported as not run.
- [ ] **Step 6: Commit** both files as "Add the issue pull request script"
