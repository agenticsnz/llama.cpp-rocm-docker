# Release Image Build Script Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** One script that builds every image of a release from the manifest, usable as an approval gate, with a guide to it.

**Architecture:** An entry script in `.cicd/scripts/` runs the spec's phases in order and keeps the two lists (combinations and their tags). Functions with branches live in small sourced files beside it. The matrix check and the push are external scripts, each shipped as a stub.

**Tech Stack:** bash 5, `scripts/build-rocm.sh`, `scripts/release_manifest_tool.sh` (yq v4), GNU coreutils `env` in tests.

**Spec:** `docs/superpowers/specs/2026-12-10-issue-55-release-image-build-script-design.md` (issue #55).

## Global Constraints

- Command: `.cicd/scripts/build-release-images.sh [--pin-llamacpp <value>] [--pin-rocm <value>] [--pin-arch <value>] [--push] [--overwrite-existing] [--dry-run] [--verbose] [-h|--help]`.
- Exit status 0 success, 2 wrong arguments, 1 failed check, build or push.
- Stdout carries only the dry run listing, the usage for `--help`, and what `build-rocm.sh` and Docker print. Hook and push script stdout goes to stderr.
- A manifest value `X` is the file `conf/X.env`; the neutral file is `conf/build-config.env`.
- `scripts/build-rocm.sh` and `scripts/release_manifest_tool.sh` are not changed.
- Loop over arrays, never `while read` around a command, and give every external script and build `< /dev/null` (the entry's builds included), so nothing can swallow the remaining work.
- Entry scripts: `#!/usr/bin/env bash`, `set -euo pipefail`, executable, `unset CDPATH`, `cd` to their own repository root. Stubs are executable.
- Source files define functions only. No file has a call graph deeper than two. Every function with a branch or loop has its own tests.
- No abbreviated names, tests included. Every variable has a comment on the line before it. Every function has a doc comment of at least three sentences covering parameters and return status. Every block of more than four lines has a comment.
- Every test has a header comment: what it tests, the expected outcome, and its scenario copied verbatim.
- Tests never start a real Docker build.
- Commits name their files and carry no attribution lines. `.devcontainer/` and `conf/` changes stay uncommitted.

## Review Focus

Each has its test in the task named.

- A hook, push script or build that reads standard input swallows the rest of the work (Task 7).
- The manifest cannot be read, and the run carries on with nothing (Task 3).
- `build-rocm.sh --dry-run` succeeds but prints no tag line (Task 5).
- A push script path containing spaces (Task 4).
- A pin that is only the start of a listed value, such as `amd-10.1` (Task 3).

## File Structure

| File | Responsibility |
|---|---|
| `.cicd/scripts/check-matrix.sh` | Default matrix hook (stub) |
| `.cicd/scripts/push-image.sh` | Default push script (stub) |
| `.cicd/scripts/release-arguments.sh` | Reading the command line |
| `.cicd/scripts/release-combinations.sh` | Manifest values, pins, combinations |
| `.cicd/scripts/release-hooks.sh` | Calling the matrix hook and the push script |
| `.cicd/scripts/release-images.sh` | Calling `build-rocm.sh`, tags |
| `.cicd/scripts/release-report.sh` | Listing images on stderr |
| `.cicd/scripts/build-release-images.sh` | Entry script |
| `tests/cicd_release_lib.sh` | Fixture and stubs |
| `docs/release-build-guide.md` | Guide |

A "combination" is one string `"<llamacpp> <rocm> <arch>"`. The existing `tests/cicd_test_lib.sh` supplies `new_fixture`, `run`, `run_tests`, `fail`, `expect_eq`, `expect_status`, `expect_stderr`, `LOG`, `REPO`, `CS`, `SRC`, `MANIFEST`, `FIXTURE` and `write_stub`; `script-args.sh` supplies `usage_error` and `check_failed`.

---

### Task 1: Test fixture and the two default scripts

**Files:**
- Create: `tests/cicd_release_lib.sh`, `.cicd/scripts/check-matrix.sh`, `.cicd/scripts/push-image.sh`
- Test: `tests/test_cicd_release_stubs.sh`

**Interfaces:**
- Produces: `check-matrix.sh --llamacpp <v> --rocm <v> --arch <v>` (status 0, warns on stderr that no matrix check was done); `push-image.sh [--check] [--overwrite-existing] <image:tag>...` (status 0, says on stderr that nothing was pushed).

- [ ] **Step 1: Write the fixture** `tests/cicd_release_lib.sh`

```bash
#!/usr/bin/env bash
# Shared by tests/test_cicd_release_*.sh. Sourced, not run.
source "$(dirname "${BASH_SOURCE[0]}")/cicd_test_lib.sh"
eval "base_$(declare -f new_fixture)"

write_axis() {  # write_axis <manifest-key> [value...]
    local axis="$1"; shift
    if [ "$#" -eq 0 ]; then printf '  %s: []\n' "$axis"; return; fi
    printf '  %s:\n' "$axis"; printf '    - %s\n' "$@"
}

write_manifest() {  # write_manifest "<llamacpp values>" "<rocm values>" "<arch values>"
    { printf 'release_version: "1.2.0"\nis_dev: true\nsupport:\n'
      write_axis llama-cpp $1; write_axis amd-rocm $2; write_axis amd-arch $3
    } > "$MANIFEST"
}

write_build_stub() {
    cat > "$REPO/scripts/build-rocm.sh" <<'EOF'
#!/usr/bin/env bash
dry_run=0 verbose=0 llamacpp= rocm= arch= config=
while [ "$#" -gt 0 ]; do
    case "$1" in
        --llamacpp-env) llamacpp="$(basename "$2" .env)"; shift 2 ;;
        --rocm-env) rocm="$(basename "$2" .env)"; shift 2 ;;
        --arch-env) arch="$(basename "$2" .env)"; shift 2 ;;
        --config-env) config="$2"; shift 2 ;;
        --dry-run) dry_run=1; shift ;;
        --verbose) verbose=1; shift ;;
        *) shift ;;
    esac
done
combination="$llamacpp $rocm $arch"
echo "$combination dry=$dry_run verbose=$verbose config=$config" >> "$LOG/build-rocm"
if [ "$dry_run" -eq 1 ]; then
    [[ " $STUB_DRY_FAIL " == *" $rocm "* ]] && { echo "bad configuration" >&2; exit 2; }
    image="registry/image-$llamacpp-$rocm-$arch"
    [ -n "$STUB_SHARED_TAG" ] && image=registry/shared
    echo "--build-arg X=1"
    [ "$STUB_NO_TAG" = 1 ] && exit 0
    echo "--tag $image:1.2.0-dev"
    [ "$STUB_TWO_TAGS" = 1 ] && echo "--tag $image:latest"
    exit 0
fi
echo "start $combination" >> "$LOG/events"
echo "building $combination" >&2
[ "$STUB_READ_STDIN" = 1 ] && cat > /dev/null
[ "$STUB_INTERRUPT" = "$rocm" ] && { kill -INT "$PPID"; sleep 0.2; exit 1; }
[ "$STUB_TERMINATE" = "$rocm" ] && { kill -TERM "$PPID"; sleep 0.2; }
echo "end $combination" >> "$LOG/events"
[[ " $STUB_BUILD_FAIL " == *" $rocm "* ]] && exit 2
exit 0
EOF
    chmod +x "$REPO/scripts/build-rocm.sh"
}

write_hook_stubs() {
    write_stub matrix <<'EOF'
echo "$*" >> "$LOG/matrix"
echo matrix >> "$LOG/events"
[ "$STUB_READ_STDIN" = 1 ] && cat > /dev/null
[ -n "$STUB_MATRIX_STDOUT" ] && echo "$STUB_MATRIX_STDOUT"
[ -n "$STUB_MATRIX_STDERR" ] && echo "$STUB_MATRIX_STDERR" >&2
rocm="$4"
[[ " $STUB_INCOMPATIBLE " == *" $rocm "* ]] && { echo "unsupported pair" >&2; exit 3; }
[ "$STUB_MATRIX_ERROR" = "$rocm" ] && exit "$STUB_MATRIX_ERROR_STATUS"
exit 0
EOF
    write_stub push <<'EOF'
echo "$*" >> "$LOG/push"
[ "$STUB_READ_STDIN" = 1 ] && cat > /dev/null
failing="$STUB_PUSH_FAIL"
if [ "$1" = --check ]; then echo check >> "$LOG/events"; failing="$STUB_CHECK_FAIL"; else echo push >> "$LOG/events"; fi
for value in $failing; do [[ "$*" == *"$value"* ]] && exit 1; done
exit 0
EOF
}

new_fixture() {
    base_new_fixture
    write_manifest llamacpp-v0.5.0 'amd-7.14.1 amd-10.1.0' amd-gfx1200
    write_build_stub
    write_hook_stubs
    export MATRIX_SCRIPT="$FIXTURE/bin/matrix" IMAGE_PUSH_SCRIPT="$FIXTURE/bin/push"
    export STUB_DRY_FAIL= STUB_BUILD_FAIL= STUB_SHARED_TAG= STUB_NO_TAG=0 STUB_TWO_TAGS=0 STUB_READ_STDIN=0
    export STUB_INTERRUPT= STUB_TERMINATE= STUB_INCOMPATIBLE= STUB_MATRIX_ERROR= STUB_MATRIX_ERROR_STATUS=2
    export STUB_MATRIX_STDOUT= STUB_MATRIX_STDERR= STUB_CHECK_FAIL= STUB_PUSH_FAIL=
    RELEASE="$CS/build-release-images.sh"
}

use_real_build_rocm() {
    cp "$SRC/scripts/build-rocm.sh" "$REPO/scripts/"
    mkdir -p "$REPO/src/docker"
    cp "$SRC/src/docker/Dockerfile.rocm" "$REPO/src/docker/"
    cp "$SRC"/conf/{llamacpp-v0.5.0,amd-7.14.1,amd-10.1.0,amd-gfx1200,build-config}.env "$REPO/conf/"
}

release() { run "$RELEASE" "$@"; }
release_with_signals() { run env --default-signal=INT,TERM "$RELEASE" "$@"; }
real_builds() { grep ' dry=0 ' "$LOG/build-rocm" 2> /dev/null | awk '{print $1, $2, $3}'; }
build_count() { real_builds | wc -l; }
pushes() { grep -v -- '^--check' "$LOG/push" 2> /dev/null; }
checks() { grep -- '^--check' "$LOG/push" 2> /dev/null; }
error_line() { grep -nF -- "$1" "$LOG/err" | head -1 | cut -d: -f1; }
expect_no_builds() { expect_eq "$(build_count)" 0; }
```

- [ ] **Step 2: Write the failing tests.** Each test file in this plan starts with `source "$(dirname "${BASH_SOURCE[0]}")/cicd_release_lib.sh"` and ends with `run_tests "$@"`.

**The default hook approves**

```gherkin
Scenario: The default hook approves
  Given MATRIX_SCRIPT is not set
  When check-matrix.sh runs for a combination
  Then it exits 0
```

```bash
test_default_hook_approves() { run "$CS/check-matrix.sh" --llamacpp a --rocm b --arch c; expect_status 0; }
```

**The default hook warns that nothing was checked**

```gherkin
Scenario: The default hook warns that nothing was checked
  Given MATRIX_SCRIPT is not set
  When check-matrix.sh runs for a combination
  Then stderr says no matrix check was done
```

```bash
test_default_hook_warns() { run "$CS/check-matrix.sh" --llamacpp a --rocm b --arch c; expect_stderr 'no matrix check was done'; }
```

**The default push script succeeds**

```gherkin
Scenario: The default push script succeeds
  Given IMAGE_PUSH_SCRIPT is not set
  When push-image.sh runs with an image tag
  Then it exits 0
```

```bash
test_default_push_succeeds() { run "$CS/push-image.sh" registry/image:1; expect_status 0; }
```

**The default push script says nothing was pushed**

```gherkin
Scenario: The default push script says nothing was pushed
  Given IMAGE_PUSH_SCRIPT is not set
  When push-image.sh runs with an image tag
  Then stderr says nothing was pushed
```

```bash
test_default_push_says_nothing_pushed() { run "$CS/push-image.sh" registry/image:1; expect_stderr 'nothing was pushed'; }
```

**The default push script accepts the overwrite flag**

```gherkin
Scenario: The default push script accepts the overwrite flag
  Given IMAGE_PUSH_SCRIPT is not set
  When push-image.sh runs with --overwrite-existing and an image tag
  Then it exits 0
```

```bash
test_default_push_accepts_overwrite() { run "$CS/push-image.sh" --overwrite-existing registry/image:1; expect_status 0; }
```

**The default push script allows the check**

```gherkin
Scenario: The default push script allows the check
  Given IMAGE_PUSH_SCRIPT is not set
  When push-image.sh runs with --check and an image tag
  Then it exits 0
```

```bash
test_default_push_allows_check() { run "$CS/push-image.sh" --check registry/image:1; expect_status 0; }
```

- [ ] **Step 3: Verify red** — `bash tests/test_cicd_release_stubs.sh`. Expected: all FAIL (scripts not found).
- [ ] **Step 4: Implement the two stubs**
- [ ] **Step 5: Verify green** — same command. Expected: `=== 6 passed, 0 failed ===`
- [ ] **Step 6: Commit** the four files as "Add the default matrix and push stubs"

---

### Task 2: Reading the command line

**Files:**
- Create: `.cicd/scripts/release-arguments.sh`
- Test: `tests/test_cicd_release_arguments.sh`

**Interfaces:**
- Produces: `apply_release_arguments "$@"` sets `PIN_LLAMACPP`, `PIN_ROCM`, `PIN_ARCH` (empty when not given) and `PUSH`, `OVERWRITE_EXISTING`, `DRY_RUN`, `VERBOSE`, `SHOW_HELP` (`yes` or `no`); status 2 with a message on stderr for an unknown argument, a pin without a value, a repeated pin, or `--overwrite-existing` without `--push`. `apply_pin <variable-name> <flag> <value>` sets that variable; status 2 when the value is empty or the variable is already set.

- [ ] **Step 1: Write the failing tests.** The file defines `library() { source "$CS/release-arguments.sh" || exit 1; }`.

**No arguments give the defaults**

```gherkin
Scenario: No arguments give the defaults
  Given no arguments
  When apply_release_arguments reads them
  Then the pins are empty and every switch is no
```

```bash
test_defaults() { library; apply_release_arguments; expect_eq "$PIN_LLAMACPP|$PIN_ROCM|$PIN_ARCH|$PUSH|$OVERWRITE_EXISTING|$DRY_RUN|$VERBOSE|$SHOW_HELP" '|||no|no|no|no|no'; }
```

**Every flag is read**

```gherkin
Scenario: Every flag is read
  Given all three pins and every switch
  When apply_release_arguments reads them
  Then each variable holds its value
```

```bash
test_every_flag() {
    library; apply_release_arguments --pin-llamacpp a --pin-rocm b --pin-arch c --push --overwrite-existing --dry-run --verbose --help
    expect_eq "$PIN_LLAMACPP|$PIN_ROCM|$PIN_ARCH|$PUSH|$OVERWRITE_EXISTING|$DRY_RUN|$VERBOSE|$SHOW_HELP" 'a|b|c|yes|yes|yes|yes|yes'
}
```

**An unknown argument is rejected by the reader**

```gherkin
Scenario: An unknown argument is rejected by the reader
  Given the argument --tag-latest
  When apply_release_arguments reads it
  Then its status is 2
```

```bash
test_reader_rejects_unknown() { library; local status=0; apply_release_arguments --tag-latest 2> /dev/null || status=$?; expect_eq "$status" 2; }
```

**The reader rejects an overwrite without a push**

```gherkin
Scenario: The reader rejects an overwrite without a push
  Given the argument --overwrite-existing alone
  When apply_release_arguments reads it
  Then its status is 2
```

```bash
test_reader_rejects_overwrite_alone() { library; local status=0; apply_release_arguments --overwrite-existing 2> /dev/null || status=$?; expect_eq "$status" 2; }
```

**A pin value is stored**

```gherkin
Scenario: A pin value is stored
  Given an unset pin variable
  When apply_pin stores amd-10.1.0
  Then the variable holds it
```

```bash
test_pin_stored() { library; local pin=''; apply_pin pin --pin-rocm amd-10.1.0; expect_eq "$pin" amd-10.1.0; }
```

**An empty pin value is rejected**

```gherkin
Scenario: An empty pin value is rejected
  Given an unset pin variable
  When apply_pin receives an empty value
  Then its status is 2
```

```bash
test_pin_empty() { library; local pin='' status=0; apply_pin pin --pin-rocm '' 2> /dev/null || status=$?; expect_eq "$status" 2; }
```

**A second value for a pin is rejected**

```gherkin
Scenario: A second value for a pin is rejected
  Given a pin variable that is already set
  When apply_pin receives another value
  Then its status is 2
```

```bash
test_pin_twice() { library; local pin=first status=0; apply_pin pin --pin-rocm second 2> /dev/null || status=$?; expect_eq "$status" 2; }
```

- [ ] **Step 2: Verify red** — `bash tests/test_cicd_release_arguments.sh`. Expected: all FAIL.
- [ ] **Step 3: Implement both functions** (`printf -v "$1"` stores the pin)
- [ ] **Step 4: Verify green** — same command. Expected: `=== 7 passed, 0 failed ===`
- [ ] **Step 5: Commit** both files as "Read the release build arguments"

---

### Task 3: Manifest values and combinations

**Files:**
- Create: `.cicd/scripts/release-combinations.sh`
- Test: `tests/test_cicd_release_combinations.sh`

**Interfaces:**
- Produces: `list_axis_values <manifest-key> <pin>` (keys `llama-cpp`, `amd-rocm`, `amd-arch`; prints values one per line, or only the pin when it is listed; status 1 with a message when the manifest tool fails, the axis is empty or the pin is not listed; runs `scripts/release_manifest_tool.sh --list` from the repository root, the current directory). `list_combinations "<llamacpp lines>" "<rocm lines>" "<arch lines>"` (prints one combination per line, ordered llama.cpp, ROCm, architecture).

- [ ] **Step 1: Write the failing tests.** The file defines `library() { source "$CS/release-combinations.sh" || exit 1; }`.

**Listed values are printed**

```gherkin
Scenario: Listed values are printed
  Given two ROCm versions in the manifest
  When list_axis_values runs without a pin
  Then it prints both
```

```bash
test_values_listed() { library; expect_eq "$(list_axis_values amd-rocm '' | paste -sd,)" amd-7.14.1,amd-10.1.0; }
```

**A listed pin is the only value**

```gherkin
Scenario: A listed pin is the only value
  Given two ROCm versions in the manifest
  When list_axis_values runs with the pin amd-10.1.0
  Then it prints only amd-10.1.0
```

```bash
test_pin_only_value() { library; expect_eq "$(list_axis_values amd-rocm amd-10.1.0)" amd-10.1.0; }
```

**Part of a value is not a listed pin**

```gherkin
Scenario: Part of a value is not a listed pin
  Given the manifest lists amd-10.1.0
  When list_axis_values runs with the pin amd-10.1
  Then it fails naming amd-10.1
```

```bash
test_partial_pin() { library; run list_axis_values amd-rocm amd-10.1; expect_status 1; expect_stderr amd-10.1; }
```

**An axis with no values fails**

```gherkin
Scenario: An axis with no values fails
  Given the manifest lists no architecture
  When list_axis_values runs for amd-arch
  Then it fails
```

```bash
test_axis_empty() { library; write_manifest llamacpp-v0.5.0 amd-10.1.0 ''; run list_axis_values amd-arch ''; expect_status 1; }
```

**An unreadable manifest fails**

```gherkin
Scenario: An unreadable manifest fails
  Given the manifest file is missing
  When list_axis_values runs
  Then it fails
```

```bash
test_manifest_missing() { library; rm "$MANIFEST"; run list_axis_values amd-rocm ''; expect_status 1; }
```

**One value per axis gives one combination**

```gherkin
Scenario: One value per axis gives one combination
  Given one value on each axis
  When list_combinations runs
  Then it prints one combination
```

```bash
test_one_combination() { library; expect_eq "$(list_combinations a b c)" 'a b c'; }
```

**Several values give every combination in order**

```gherkin
Scenario: Several values give every combination in order
  Given one llama.cpp value, two ROCm values and two architectures
  When list_combinations runs
  Then it prints four combinations ordered by ROCm then architecture
```

```bash
test_many_combinations() { library; expect_eq "$(list_combinations a $'b\nc' $'d\ne' | paste -sd,)" 'a b d,a b e,a c d,a c e'; }
```

**An empty list gives no combination**

```gherkin
Scenario: An empty list gives no combination
  Given no architecture values
  When list_combinations runs
  Then it prints nothing
```

```bash
test_no_combination() { library; expect_eq "$(list_combinations a b '')" ''; }
```

- [ ] **Step 2: Verify red** — `bash tests/test_cicd_release_combinations.sh`. Expected: all FAIL.
- [ ] **Step 3: Implement both functions**
- [ ] **Step 4: Verify green** — same command. Expected: `=== 8 passed, 0 failed ===`
- [ ] **Step 5: Commit** both files as "Work out the release combinations"

---

### Task 4: Calling the hooks

**Files:**
- Create: `.cicd/scripts/release-hooks.sh`
- Test: `tests/test_cicd_release_hooks.sh`

**Interfaces:**
- Produces:
  - `resolve_hook_path <value> <default>`: prints `<value>`, or `<default>` when empty, made absolute against the current directory.
  - `check_matrix <script> <verbose yes|no> <llamacpp> <rocm> <arch>`: status 0 compatible; 3 incompatible (prints `Skipped <combination>: incompatible. <reason>` on stderr only when verbose); 1 for any other hook status (prints the status and the hook's stderr). The hook's other stderr is passed on.
  - `run_push_script <script> <check yes|no> <overwrite yes|no> <tag>...`: calls `<script> [--check] [--overwrite-existing] <tag>...` and returns its status.
  - Both calls give the script `< /dev/null` and send its stdout to stderr. To capture only the hook's stderr: `reason="$("$script" ... 2>&1 1>&3 < /dev/null)"` with `3>&2` on the assignment's group.

- [ ] **Step 1: Write the failing tests.** The file defines `library() { source "$CS/release-hooks.sh" || exit 1; }`, `matrix() { run check_matrix "$MATRIX_SCRIPT" "$1" llamacpp-v0.5.0 amd-10.1.0 amd-gfx1200; }` and `push() { run run_push_script "$IMAGE_PUSH_SCRIPT" "$@"; }`.

**An unset hook uses the default**

```gherkin
Scenario: An unset hook uses the default
  Given an empty value and the default /defaults/hook
  When resolve_hook_path runs
  Then it prints /defaults/hook
```

```bash
test_default_path() { library; expect_eq "$(resolve_hook_path '' /defaults/hook)" /defaults/hook; }
```

**A relative hook path is made absolute**

```gherkin
Scenario: A relative hook path is made absolute
  Given the value hooks/matrix
  When resolve_hook_path runs
  Then it prints that path under the current directory
```

```bash
test_relative_path() { library; expect_eq "$(resolve_hook_path hooks/matrix /defaults/hook)" "$PWD/hooks/matrix"; }
```

**An absolute hook path is kept**

```gherkin
Scenario: An absolute hook path is kept
  Given the value /opt/hook
  When resolve_hook_path runs
  Then it prints /opt/hook
```

```bash
test_absolute_path() { library; expect_eq "$(resolve_hook_path /opt/hook /defaults/hook)" /opt/hook; }
```

**A compatible answer is status 0**

```gherkin
Scenario: A compatible answer is status 0
  Given a hook that exits 0
  When check_matrix runs
  Then its status is 0
```

```bash
test_compatible() { library; matrix no; expect_status 0; }
```

**An incompatible answer is silent**

```gherkin
Scenario: An incompatible answer is silent
  Given a hook that exits 3 and verbose no
  When check_matrix runs
  Then its status is 3 and stderr is empty
```

```bash
test_incompatible_silent() { library; export STUB_INCOMPATIBLE=amd-10.1.0; matrix no; expect_status 3; expect_eq "$(cat "$LOG/err")" ''; }
```

**An incompatible answer is explained when verbose**

```gherkin
Scenario: An incompatible answer is explained when verbose
  Given a hook that exits 3 and verbose yes
  When check_matrix runs
  Then stderr holds the combination and the reason
```

```bash
test_incompatible_verbose() { library; export STUB_INCOMPATIBLE=amd-10.1.0; matrix yes; expect_stderr 'Skipped llamacpp-v0.5.0 amd-10.1.0 amd-gfx1200: incompatible. unsupported pair'; }
```

**Another status is a failed check**

```gherkin
Scenario: Another status is a failed check
  Given a hook that exits 1
  When check_matrix runs
  Then its status is 1
```

```bash
test_check_failed() { library; export STUB_MATRIX_ERROR=amd-10.1.0 STUB_MATRIX_ERROR_STATUS=1; matrix no; expect_status 1; }
```

**The push script receives only the tags**

```gherkin
Scenario: The push script receives only the tags
  Given check no and overwrite no
  When run_push_script runs with two tags
  Then the script receives those two tags
```

```bash
test_push_plain() { library; push no no a:1 a:latest; expect_eq "$(cat "$LOG/push")" 'a:1 a:latest'; }
```

**The push script receives the check flag**

```gherkin
Scenario: The push script receives the check flag
  Given check yes and overwrite no
  When run_push_script runs
  Then the script receives --check before the tags
```

```bash
test_push_check() { library; push yes no a:1; expect_eq "$(cat "$LOG/push")" '--check a:1'; }
```

**The push script receives both flags**

```gherkin
Scenario: The push script receives both flags
  Given check yes and overwrite yes
  When run_push_script runs
  Then the script receives --check --overwrite-existing before the tags
```

```bash
test_push_both_flags() { library; push yes yes a:1; expect_eq "$(cat "$LOG/push")" '--check --overwrite-existing a:1'; }
```

**A push script path may contain spaces**

```gherkin
Scenario: A push script path may contain spaces
  Given the push script is in a directory whose name has a space
  When run_push_script runs
  Then the script is called
```

```bash
test_push_path_with_spaces() {
    library; mkdir "$FIXTURE/push dir"; cp "$IMAGE_PUSH_SCRIPT" "$FIXTURE/push dir/push"
    run run_push_script "$FIXTURE/push dir/push" no no a:1; expect_status 0; expect_eq "$(cat "$LOG/push")" a:1
}
```

- [ ] **Step 2: Verify red** — `bash tests/test_cicd_release_hooks.sh`. Expected: all FAIL.
- [ ] **Step 3: Implement the three functions**
- [ ] **Step 4: Verify green** — same command. Expected: `=== 11 passed, 0 failed ===`
- [ ] **Step 5: Commit** both files as "Call the matrix hook and the push script"

---

### Task 5: Calling build-rocm.sh, tags and listing

**Files:**
- Create: `.cicd/scripts/release-images.sh`, `.cicd/scripts/release-report.sh`
- Test: `tests/test_cicd_release_images.sh`

**Interfaces:**
- Produces:
  - `run_build_rocm "<combination>" [flag...]`: runs `scripts/build-rocm.sh --llamacpp-env conf/<l>.env --rocm-env conf/<r>.env --arch-env conf/<a>.env --config-env conf/build-config.env [flag...]` from the current directory with `< /dev/null`; returns its status.
  - `resolve_image_tags "<combination>"`: prints the `--tag` values of a `--dry-run`, space separated; status 1 when that fails or prints none.
  - `find_shared_tag`: tags on stdin, one per line; prints the first repeated one, status 0; status 1 when none repeats.
  - `report_images <heading> [combination...]`: prints `<heading>: <combination>` per combination to stderr.

- [ ] **Step 1: Write the failing tests.** The file defines `library() { source "$CS/release-images.sh" || exit 1; source "$CS/release-report.sh" || exit 1; }` and `COMBINATION='llamacpp-v0.5.0 amd-10.1.0 amd-gfx1200'`.

**build-rocm.sh receives the four files**

```gherkin
Scenario: build-rocm.sh receives the four files
  Given a combination
  When run_build_rocm runs with --dry-run
  Then build-rocm.sh receives its three files, conf/build-config.env and the flag
```

```bash
test_build_arguments() {
    library; run_build_rocm "$COMBINATION" --dry-run > /dev/null
    expect_eq "$(cat "$LOG/build-rocm")" "$COMBINATION dry=1 verbose=0 config=conf/build-config.env"
}
```

**One tag is resolved**

```gherkin
Scenario: One tag is resolved
  Given a dry run that prints one tag
  When resolve_image_tags runs
  Then it prints that tag
```

```bash
test_one_tag() { library; expect_eq "$(resolve_image_tags "$COMBINATION")" registry/image-llamacpp-v0.5.0-amd-10.1.0-amd-gfx1200:1.2.0-dev; }
```

**Two tags are resolved**

```gherkin
Scenario: Two tags are resolved
  Given a dry run that prints two tags
  When resolve_image_tags runs
  Then it prints both on one line
```

```bash
test_two_tags() { library; export STUB_TWO_TAGS=1; expect_eq "$(resolve_image_tags "$COMBINATION" | wc -w)" 2; }
```

**A failed dry run resolves nothing**

```gherkin
Scenario: A failed dry run resolves nothing
  Given a dry run that exits 2
  When resolve_image_tags runs
  Then it fails
```

```bash
test_dry_run_failed() { library; export STUB_DRY_FAIL=amd-10.1.0; run resolve_image_tags "$COMBINATION"; expect_status 1; }
```

**A dry run without a tag resolves nothing**

```gherkin
Scenario: A dry run without a tag resolves nothing
  Given a dry run that exits 0 and prints no tag line
  When resolve_image_tags runs
  Then it fails
```

```bash
test_no_tag_line() { library; export STUB_NO_TAG=1; run resolve_image_tags "$COMBINATION"; expect_status 1; }
```

**A repeated tag is found**

```gherkin
Scenario: A repeated tag is found
  Given the tags a, b and a
  When find_shared_tag reads them
  Then it prints a
```

```bash
test_repeated_tag() { library; expect_eq "$(printf 'a\nb\na\n' | find_shared_tag)" a; }
```

**Different tags are not shared**

```gherkin
Scenario: Different tags are not shared
  Given the tags a and b
  When find_shared_tag reads them
  Then it fails
```

```bash
test_different_tags() { library; ! printf 'a\nb\n' | find_shared_tag || fail found; }
```

**No tags are not shared**

```gherkin
Scenario: No tags are not shared
  Given no tags
  When find_shared_tag reads them
  Then it fails
```

```bash
test_no_tags() { library; ! find_shared_tag < /dev/null || fail found; }
```

**Each image is listed under its heading**

```gherkin
Scenario: Each image is listed under its heading
  Given two combinations
  When report_images runs with the heading Pushed
  Then stderr has a Pushed line for each
```

```bash
test_images_listed() { library; run report_images Pushed 'a b c' 'd e f'; expect_eq "$(cat "$LOG/err")" $'Pushed: a b c\nPushed: d e f'; }
```

**No images give no lines**

```gherkin
Scenario: No images give no lines
  Given no combinations
  When report_images runs
  Then stderr is empty
```

```bash
test_no_images_listed() { library; run report_images Pushed; expect_eq "$(cat "$LOG/err")" ''; }
```

- [ ] **Step 2: Verify red** — `bash tests/test_cicd_release_images.sh`. Expected: all FAIL.
- [ ] **Step 3: Implement the four functions**
- [ ] **Step 4: Verify green** — same command. Expected: `=== 10 passed, 0 failed ===`
- [ ] **Step 5: Commit** the three files as "Resolve release images with build-rocm.sh"

---

### Task 6: The entry script up to the dry run

**Files:**
- Create: `.cicd/scripts/build-release-images.sh`
- Test: `tests/test_cicd_release_resolve.sh`

**Interfaces:**
- Consumes: everything from Tasks 1 to 5.
- Produces: arrays `COMBINATIONS` and `IMAGE_TAGS` (same index; tags space separated), and `PUSH_SCRIPT`, `PUSH_AVAILABLE` (`yes`/`no`) for Tasks 7 and 8.

- [ ] **Step 1: Write the failing tests**

**Help prints usage**

```gherkin
Scenario: Help prints usage
  Given any release
  When the script runs with --help
  Then it exits 0 with usage on stdout
```

```bash
test_help() { release --help; expect_status 0; grep -qF -- --pin-rocm "$LOG/out" || fail usage; }
```

**An unknown argument is a usage error**

```gherkin
Scenario: An unknown argument is a usage error
  Given a release with one image
  When the script runs with --tag-latest
  Then it exits 2 with usage on stderr
```

```bash
test_unknown_argument() { release --tag-latest; expect_status 2; expect_stderr Usage; }
```

**A pin without a value is a usage error**

```gherkin
Scenario: A pin without a value is a usage error
  Given a release with one image
  When the script runs with --pin-rocm as the last argument
  Then it exits 2 with usage on stderr
```

```bash
test_pin_without_value() { release --pin-rocm; expect_status 2; expect_stderr Usage; }
```

**A repeated pin is a usage error**

```gherkin
Scenario: A repeated pin is a usage error
  Given the manifest lists amd-7.14.1 and amd-10.1.0
  When the script runs with --pin-rocm amd-7.14.1 --pin-rocm amd-10.1.0
  Then it exits 2 with usage on stderr
```

```bash
test_repeated_pin() { release --pin-rocm amd-7.14.1 --pin-rocm amd-10.1.0; expect_status 2; expect_stderr Usage; }
```

**The overwrite flag without --push is a usage error**

```gherkin
Scenario: The overwrite flag without --push is a usage error
  Given a release with one image
  When the script runs with --overwrite-existing and without --push
  Then it exits 2 with usage on stderr
```

```bash
test_overwrite_without_push() { release --overwrite-existing; expect_status 2; expect_stderr Usage; }
```

**A pin outside the manifest stops the run**

```gherkin
Scenario: A pin outside the manifest stops the run
  Given the manifest does not list amd-10.2.0
  When the script runs with --pin-rocm amd-10.2.0
  Then it exits 1 naming amd-10.2.0 and nothing is built
```

```bash
test_pin_outside() { release --pin-rocm amd-10.2.0; expect_status 1; expect_stderr amd-10.2.0; expect_no_builds; }
```

**A bad pin is found before anything else**

```gherkin
Scenario: A bad pin is found before anything else
  Given the manifest does not list amd-10.2.0
  When the script runs with --pin-rocm amd-10.2.0
  Then neither the matrix hook nor build-rocm.sh is called
```

```bash
test_bad_pin_first() { release --pin-rocm amd-10.2.0; [ ! -e "$LOG/matrix" ] && [ ! -e "$LOG/build-rocm" ] || fail called; }
```

**An empty axis stops the run**

```gherkin
Scenario: An empty axis stops the run
  Given the manifest lists no architecture
  When the script runs
  Then it exits 1 and nothing is built
```

```bash
test_empty_axis() { write_manifest llamacpp-v0.5.0 amd-10.1.0 ''; release; expect_status 1; expect_no_builds; }
```

**The hook receives the manifest values**

```gherkin
Scenario: The hook receives the manifest values
  Given the combination llamacpp-v0.5.0, amd-10.1.0 and amd-gfx1200
  When the script checks it
  Then MATRIX_SCRIPT receives --llamacpp llamacpp-v0.5.0 --rocm amd-10.1.0 --arch amd-gfx1200
```

```bash
test_hook_values() { release --dry-run --pin-rocm amd-10.1.0; expect_eq "$(cat "$LOG/matrix")" '--llamacpp llamacpp-v0.5.0 --rocm amd-10.1.0 --arch amd-gfx1200'; }
```

**The hook runs in a dry run**

```gherkin
Scenario: The hook runs in a dry run
  Given a release with one image
  When the script runs with --dry-run
  Then MATRIX_SCRIPT is called once
```

```bash
test_hook_in_dry_run() { release --dry-run --pin-rocm amd-10.1.0; expect_eq "$(wc -l < "$LOG/matrix")" 1; }
```

**A relative hook path is taken from the repository root**

```gherkin
Scenario: A relative hook path is taken from the repository root
  Given MATRIX_SCRIPT is a path relative to the repository root and the current directory is elsewhere
  When the script runs
  Then that hook is called
```

```bash
test_relative_hook() {
    mkdir "$REPO/hooks"; cp "$MATRIX_SCRIPT" "$REPO/hooks/matrix"; export MATRIX_SCRIPT=hooks/matrix
    cd "$FIXTURE"; release --dry-run; expect_status 0; [ -s "$LOG/matrix" ] || fail "not called"
}
```

**Hook warnings are shown**

```gherkin
Scenario: Hook warnings are shown
  Given the hook exits 0 and writes a warning to stderr
  When the script runs
  Then stderr holds the warning
```

```bash
test_hook_warning() { export STUB_MATRIX_STDERR=careful; release --dry-run; expect_stderr careful; }
```

**Hook errors are shown**

```gherkin
Scenario: Hook errors are shown
  Given the hook exits 1 and writes a message to stderr
  When the script runs
  Then stderr holds the message
```

```bash
test_hook_error() { export STUB_MATRIX_STDERR=broken STUB_MATRIX_ERROR=amd-7.14.1 STUB_MATRIX_ERROR_STATUS=1; release --dry-run; expect_stderr broken; }
```

**Hook output stays out of the listing**

```gherkin
Scenario: Hook output stays out of the listing
  Given the hook writes a line to stdout
  When the script runs with --dry-run
  Then stdout holds only build lines
```

```bash
test_hook_output() { export STUB_MATRIX_STDOUT=noise; release --dry-run; expect_eq "$(grep -vc '^build ' "$LOG/out")" 0; }
```

**A skip is silent by default**

```gherkin
Scenario: A skip is silent by default
  Given the hook exits 3 with a reason for one combination
  When the script runs without --verbose
  Then stderr holds neither the combination nor the reason
```

```bash
test_skip_silent() { export STUB_INCOMPATIBLE=amd-7.14.1; release --dry-run; ! grep -qE 'amd-7.14.1|unsupported pair' "$LOG/err" || fail reported; }
```

**A skip is reported with --verbose**

```gherkin
Scenario: A skip is reported with --verbose
  Given the hook exits 3 with a reason for one combination
  When the script runs with --verbose
  Then stderr names the combination and gives the reason
```

```bash
test_skip_verbose() { export STUB_INCOMPATIBLE=amd-7.14.1; release --dry-run --verbose; expect_stderr 'amd-7.14.1'; expect_stderr 'unsupported pair'; }
```

**Nothing left to build fails the run**

```gherkin
Scenario: Nothing left to build fails the run
  Given the hook exits 3 for every combination
  When the script runs
  Then it exits 1 saying nothing is left to build
```

```bash
test_nothing_left() { export STUB_INCOMPATIBLE='amd-7.14.1 amd-10.1.0'; release; expect_status 1; expect_stderr 'nothing is left to build'; }
```

**A failed check stops the run**

```gherkin
Scenario: A failed check stops the run
  Given the hook exits 2 for the second combination
  When the script runs
  Then it exits 1 and nothing is built
```

```bash
test_failed_check() { export STUB_MATRIX_ERROR=amd-10.1.0; release; expect_status 1; expect_no_builds; }
```

**A hook that exits 1 is a failed check**

```gherkin
Scenario: A hook that exits 1 is a failed check
  Given the hook exits 1 for a combination
  When the script runs
  Then it exits 1 and nothing is built
```

```bash
test_hook_exit_one() { export STUB_MATRIX_ERROR=amd-7.14.1 STUB_MATRIX_ERROR_STATUS=1; release; expect_status 1; expect_no_builds; }
```

**A missing hook script stops the run**

```gherkin
Scenario: A missing hook script stops the run
  Given MATRIX_SCRIPT names a file that does not exist
  When the script runs
  Then it exits 1 and nothing is built
```

```bash
test_missing_hook() { export MATRIX_SCRIPT="$FIXTURE/absent"; release; expect_status 1; expect_no_builds; }
```

**Tags come from build-rocm.sh**

```gherkin
Scenario: Tags come from build-rocm.sh
  Given a release version 1.2.0 with is_dev true
  When the script runs with --dry-run against the real build-rocm.sh
  Then each image is listed with the tag build-rocm.sh prints for it, ending in :1.2.0-dev
```

```bash
test_real_tags() {
    use_real_build_rocm; release --dry-run --pin-rocm amd-10.1.0; expect_status 0
    expect_eq "$(cat "$LOG/out")" 'build llamacpp-v0.5.0 amd-10.1.0 amd-gfx1200: ghcr.io/agenticsnz/llama.cpp-v0.5.0-amd-10.1.0-gfx1200:1.2.0-dev'
}
```

**A configuration error stops before any build**

```gherkin
Scenario: A configuration error stops before any build
  Given the second combination fails build-rocm.sh --dry-run
  When the script runs
  Then it exits 1 and nothing is built
```

```bash
test_configuration_error() { export STUB_DRY_FAIL=amd-10.1.0; release; expect_status 1; expect_no_builds; }
```

**Every configuration error is reported**

```gherkin
Scenario: Every configuration error is reported
  Given two combinations fail build-rocm.sh --dry-run
  When the script runs
  Then stderr names both
```

```bash
test_all_configuration_errors() { export STUB_DRY_FAIL='amd-7.14.1 amd-10.1.0'; release; expect_stderr amd-7.14.1; expect_stderr amd-10.1.0; }
```

**A shared tag stops the run**

```gherkin
Scenario: A shared tag stops the run
  Given two combinations resolve to the same image tag
  When the script runs
  Then it exits 1 naming the tag and nothing is built
```

```bash
test_shared_tag() { export STUB_SHARED_TAG=1; release; expect_status 1; expect_stderr registry/shared; expect_no_builds; }
```

**A dry run lists each image**

```gherkin
Scenario: A dry run lists each image
  Given a release with two images
  When the script runs with --dry-run
  Then stdout has one build line per image with its tags
```

```bash
test_dry_run_lists() { release --dry-run; expect_eq "$(grep -c '^build llamacpp-v0.5.0 .*: registry/image-.*:1.2.0-dev$' "$LOG/out")" 2; }
```

**A dry run builds nothing**

```gherkin
Scenario: A dry run builds nothing
  Given a release with two images
  When the script runs with --dry-run
  Then build-rocm.sh is only ever called with --dry-run
```

```bash
test_dry_run_builds_nothing() { release --dry-run; expect_status 0; expect_no_builds; }
```

**A dry run with --push lists the pushes**

```gherkin
Scenario: A dry run with --push lists the pushes
  Given a release with two images
  When the script runs with --dry-run --push
  Then stdout has one push line per image
```

```bash
test_dry_run_push_lines() { release --dry-run --push; expect_eq "$(grep -c '^push registry/image-' "$LOG/out")" 2; }
```

**The script works from any directory**

```gherkin
Scenario: The script works from any directory
  Given the current directory is outside the repository
  When the script runs with --dry-run by its full path
  Then it lists the images of the repository holding it
```

```bash
test_other_directory() { cd "$FIXTURE"; release --dry-run; expect_status 0; expect_eq "$(grep -c '^build ' "$LOG/out")" 2; }
```

- [ ] **Step 2: Verify red** — `bash tests/test_cicd_release_resolve.sh`. Expected: all FAIL except assertions of absence.
- [ ] **Step 3: Implement the entry script** in this order:
  1. `apply_release_arguments` (on failure `usage_error`); `--help` prints `Usage: <command line from Global Constraints>` to stdout and exits 0. Then `cd` to the repository root and `trap 'exit 1' INT TERM`.
  2. `MATRIX_SCRIPT` via `resolve_hook_path` with default `.cicd/scripts/check-matrix.sh`; not executable or missing: `check_failed`. `PUSH_SCRIPT` from `IMAGE_PUSH_SCRIPT`, default `.cicd/scripts/push-image.sh`.
  3. `list_axis_values` for the three axes, then `list_combinations`, read into an array with `mapfile`.
  4. `check_matrix` for each; keep status 0 in `COMBINATIONS`, drop 3, stop on 1. None left: `check_failed "Every combination is incompatible; nothing is left to build."`.
  5. `resolve_image_tags` for each, collecting failures; if any, `report_images "Configuration failed"` and exit 1.
  6. `find_shared_tag` over all tags; if found, `check_failed` naming it.
  7. Dry run: one `build <combination>: <tags>` line each, then with `--push` one `push <tags>` line each; exit 0.
- [ ] **Step 4: Verify green** — same command. Expected: `=== 28 passed, 0 failed ===`
- [ ] **Step 5: Commit** both files as "Add the release build script up to the dry run"

---

### Task 7: Building

**Files:**
- Modify: `.cicd/scripts/build-release-images.sh`
- Test: `tests/test_cicd_release_build.sh`

**Interfaces:**
- Consumes: `COMBINATIONS`, `run_build_rocm`, `report_images`.
- Produces: arrays `BUILD_FAILURES` (combinations) for Task 8.

- [ ] **Step 1: Write the failing tests**

**Every combination is built without pins**

```gherkin
Scenario: Every combination is built without pins
  Given one llama.cpp version, two ROCm versions and two architectures in the manifest
  When the script runs
  Then build-rocm.sh builds four images, one per combination
```

```bash
test_every_combination() { write_manifest llamacpp-v0.5.0 'amd-7.14.1 amd-10.1.0' 'amd-gfx1100 amd-gfx1200'; release; expect_eq "$(build_count)" 4; }
```

**A pinned axis uses only its value**

```gherkin
Scenario: A pinned axis uses only its value
  Given the manifest lists amd-7.14.1 and amd-10.1.0 and two architectures
  When the script runs with --pin-rocm amd-10.1.0
  Then two images are built, both with conf/amd-10.1.0.env
```

```bash
test_pinned_axis() {
    write_manifest llamacpp-v0.5.0 'amd-7.14.1 amd-10.1.0' 'amd-gfx1100 amd-gfx1200'; release --pin-rocm amd-10.1.0
    expect_eq "$(build_count)" 2; expect_eq "$(real_builds | grep -c ' amd-10.1.0 ')" 2
}
```

**Three pins build one image**

```gherkin
Scenario: Three pins build one image
  Given a manifest with several values on every axis
  When the script runs with all three pins
  Then exactly the pinned combination is built
```

```bash
test_three_pins() {
    write_manifest 'llamacpp-v0.5.0 llamacpp-v0.6.0' 'amd-7.14.1 amd-10.1.0' 'amd-gfx1100 amd-gfx1200'
    release --pin-llamacpp llamacpp-v0.6.0 --pin-rocm amd-10.1.0 --pin-arch amd-gfx1100
    expect_eq "$(real_builds)" 'llamacpp-v0.6.0 amd-10.1.0 amd-gfx1100'
}
```

**An incompatible combination is not built**

```gherkin
Scenario: An incompatible combination is not built
  Given the hook exits 3 for one of two combinations
  When the script runs
  Then only the other is built
```

```bash
test_incompatible_not_built() { export STUB_INCOMPATIBLE=amd-7.14.1; release; expect_eq "$(real_builds)" 'llamacpp-v0.5.0 amd-10.1.0 amd-gfx1200'; }
```

**A skip does not fail the run**

```gherkin
Scenario: A skip does not fail the run
  Given the hook exits 3 for one of two combinations and the other builds
  When the script runs
  Then it exits 0
```

```bash
test_skip_succeeds() { export STUB_INCOMPATIBLE=amd-7.14.1; release; expect_status 0; }
```

**A failed build does not stop the rest**

```gherkin
Scenario: A failed build does not stop the rest
  Given the first of two builds fails
  When the script runs
  Then the second is still built
```

```bash
test_failure_continues() { export STUB_BUILD_FAIL=amd-7.14.1; release; expect_eq "$(build_count)" 2; }
```

**Any failed build fails the run**

```gherkin
Scenario: Any failed build fails the run
  Given one of two builds fails
  When the script runs
  Then it exits 1
```

```bash
test_failure_fails_run() { export STUB_BUILD_FAIL=amd-10.1.0; release; expect_status 1; }
```

**Every failed build is listed**

```gherkin
Scenario: Every failed build is listed
  Given two of three builds fail
  When the script runs
  Then the closing report on stderr names both combinations
```

```bash
test_failures_listed() {
    write_manifest llamacpp-v0.5.0 'amd-7.14.1 amd-10.1.0 amd-10.2.0' amd-gfx1200; export STUB_BUILD_FAIL='amd-7.14.1 amd-10.2.0'; release
    expect_stderr 'Build failed: llamacpp-v0.5.0 amd-7.14.1 amd-gfx1200'; expect_stderr 'Build failed: llamacpp-v0.5.0 amd-10.2.0 amd-gfx1200'
}
```

**Reports go to stderr**

```gherkin
Scenario: Reports go to stderr
  Given one of two builds fails
  When the script runs
  Then the failure report is on stderr and not on stdout
```

```bash
test_report_stream() { export STUB_BUILD_FAIL=amd-10.1.0; release; expect_stderr 'Build failed'; ! grep -q 'Build failed' "$LOG/out" || fail stdout; }
```

**All builds succeeding exits 0**

```gherkin
Scenario: All builds succeeding exits 0
  Given every build succeeds
  When the script runs
  Then it exits 0
```

```bash
test_all_succeed() { release; expect_status 0; expect_eq "$(build_count)" 2; }
```

**Images are built one at a time**

```gherkin
Scenario: Images are built one at a time
  Given a release with two images
  When the script runs
  Then the second build starts after the first has ended
```

```bash
test_one_at_a_time() { release; expect_eq "$(grep -v matrix "$LOG/events" | awk '{print $1}' | paste -sd' ')" 'start end start end'; }
```

**An interrupt stops the run**

```gherkin
Scenario: An interrupt stops the run
  Given the first of two builds is interrupted with SIGINT
  When the script runs
  Then the second build is not started
```

```bash
test_interrupt_stops() { export STUB_INTERRUPT=amd-7.14.1; release_with_signals; expect_eq "$(build_count)" 1; }
```

**An interrupted run does not succeed**

```gherkin
Scenario: An interrupted run does not succeed
  Given a build is interrupted with SIGINT
  When the script runs
  Then it exits 1
```

```bash
test_interrupt_fails() { export STUB_INTERRUPT=amd-10.1.0; release_with_signals; expect_status 1; }
```

**A termination signal stops the run**

```gherkin
Scenario: A termination signal stops the run
  Given the script receives SIGTERM during the first of two builds
  When that build ends
  Then the second build is not started
```

```bash
test_terminate_stops() { export STUB_TERMINATE=amd-7.14.1; release_with_signals; expect_status 1; expect_eq "$(build_count)" 1; }
```

**Verbose reaches the build**

```gherkin
Scenario: Verbose reaches the build
  Given a release with one image
  When the script runs with --verbose
  Then the real build-rocm.sh call includes --verbose
```

```bash
test_verbose_build() { release --verbose --pin-rocm amd-10.1.0; grep -q ' dry=0 verbose=1 ' "$LOG/build-rocm" || fail "not passed"; }
```

**Work that reads standard input skips nothing**

```gherkin
Scenario: Work that reads standard input skips nothing
  Given the hook and each build read all of standard input
  When the script runs on two combinations
  Then both are built
```

```bash
test_stdin_not_swallowed() { export STUB_READ_STDIN=1; release; expect_status 0; expect_eq "$(build_count)" 2; }
```

- [ ] **Step 2: Verify red** — `bash tests/test_cicd_release_build.sh`. Expected: the tests that expect builds FAIL.
- [ ] **Step 3: Add the build phase** after the dry run exit: for each combination, `run_build_rocm` (with `--verbose` when set), appending failures to `BUILD_FAILURES` (call it in the entry shell itself, never in a pipeline or command substitution, so a signal reaches the script); if any, `report_images "Build failed"`; exit 1 when the array is not empty.
- [ ] **Step 4: Verify green** — same command. Expected: `=== 16 passed, 0 failed ===`
- [ ] **Step 5: Commit** both files as "Build every release image"

---

### Task 8: Checking and pushing

**Files:**
- Modify: `.cicd/scripts/build-release-images.sh`
- Test: `tests/test_cicd_release_push.sh`

**Interfaces:**
- Consumes: `IMAGE_TAGS`, `BUILD_FAILURES`, `PUSH_SCRIPT`, `run_push_script`, `report_images`.

- [ ] **Step 1: Write the failing tests**

**Each image is pushed with its tags**

```gherkin
Scenario: Each image is pushed with its tags
  Given two images with two tags each and every build succeeding
  When the script runs with --push
  Then IMAGE_PUSH_SCRIPT is called twice without --check, each time with one image's two tags
```

```bash
test_pushed_with_tags() {
    export STUB_TWO_TAGS=1; release --push
    expect_eq "$(pushes | wc -l)" 2; expect_eq "$(pushes | awk 'NF == 2' | wc -l)" 2
}
```

**A relative push path is taken from the repository root**

```gherkin
Scenario: A relative push path is taken from the repository root
  Given IMAGE_PUSH_SCRIPT is a path relative to the repository root and the current directory is elsewhere
  When the script runs with --push
  Then that script is called
```

```bash
test_relative_push() {
    mkdir "$REPO/hooks"; cp "$IMAGE_PUSH_SCRIPT" "$REPO/hooks/push"; export IMAGE_PUSH_SCRIPT=hooks/push
    cd "$FIXTURE"; release --push; [ -n "$(pushes)" ] || fail "not called"
}
```

**Nothing is pushed without --push**

```gherkin
Scenario: Nothing is pushed without --push
  Given every build succeeds
  When the script runs
  Then IMAGE_PUSH_SCRIPT is not called
```

```bash
test_no_push_flag() { release; expect_status 0; [ ! -e "$LOG/push" ] || fail called; }
```

**A failed build prevents all pushing**

```gherkin
Scenario: A failed build prevents all pushing
  Given one of two builds fails
  When the script runs with --push
  Then IMAGE_PUSH_SCRIPT is only ever called with --check
```

```bash
test_build_failure_no_push() { export STUB_BUILD_FAIL=amd-10.1.0; release --push; expect_eq "$(pushes)" ''; }
```

**A failed push does not stop the rest**

```gherkin
Scenario: A failed push does not stop the rest
  Given the push of the first of two images fails
  When the script runs with --push
  Then the second image is still pushed
```

```bash
test_push_failure_continues() { export STUB_PUSH_FAIL=amd-7.14.1; release --push; expect_eq "$(pushes | wc -l)" 2; }
```

**A failed push fails the run**

```gherkin
Scenario: A failed push fails the run
  Given one push fails
  When the script runs with --push
  Then it exits 1 naming that image
```

```bash
test_push_failure_fails() { export STUB_PUSH_FAIL=amd-10.1.0; release --push; expect_status 1; expect_stderr 'Push failed: llamacpp-v0.5.0 amd-10.1.0 amd-gfx1200'; }
```

**Every failed push is listed**

```gherkin
Scenario: Every failed push is listed
  Given two of three pushes fail
  When the script runs with --push
  Then the closing report on stderr names both images
```

```bash
test_push_failures_listed() {
    write_manifest llamacpp-v0.5.0 'amd-7.14.1 amd-10.1.0 amd-10.2.0' amd-gfx1200; export STUB_PUSH_FAIL='amd-7.14.1 amd-10.2.0'; release --push
    expect_stderr 'Push failed: llamacpp-v0.5.0 amd-7.14.1 amd-gfx1200'; expect_stderr 'Push failed: llamacpp-v0.5.0 amd-10.2.0 amd-gfx1200'
}
```

**The report names the pushed images**

```gherkin
Scenario: The report names the pushed images
  Given one of two pushes fails
  When the script runs with --push
  Then stderr lists the other image as pushed
```

```bash
test_pushed_listed() { export STUB_PUSH_FAIL=amd-7.14.1; release --push; expect_stderr 'Pushed: llamacpp-v0.5.0 amd-10.1.0 amd-gfx1200'; }
```

**A missing push script is warned about before building**

```gherkin
Scenario: A missing push script is warned about before building
  Given IMAGE_PUSH_SCRIPT names a file that does not exist
  When the script runs with --push
  Then stderr warns before the first build that nothing will be pushed
```

```bash
test_missing_push_warned() {
    export IMAGE_PUSH_SCRIPT="$FIXTURE/absent"; release --push
    [ "$(error_line 'nothing will be pushed')" -lt "$(error_line 'building ')" ] || fail order
}
```

**The warning is repeated after the builds**

```gherkin
Scenario: The warning is repeated after the builds
  Given IMAGE_PUSH_SCRIPT names a file that does not exist
  When the script runs with --push
  Then stderr warns after the last build that nothing was pushed
```

```bash
test_missing_push_repeated() {
    export IMAGE_PUSH_SCRIPT="$FIXTURE/absent"; release --push
    [ "$(error_line 'nothing was pushed')" -gt "$(grep -n 'building ' "$LOG/err" | tail -1 | cut -d: -f1)" ] || fail order
}
```

**A missing push script does not stop the builds**

```gherkin
Scenario: A missing push script does not stop the builds
  Given IMAGE_PUSH_SCRIPT names a file that does not exist and a release with two images
  When the script runs with --push
  Then both images are built
```

```bash
test_missing_push_builds() { export IMAGE_PUSH_SCRIPT="$FIXTURE/absent"; release --push; expect_eq "$(build_count)" 2; }
```

**A missing push script does not fail the run**

```gherkin
Scenario: A missing push script does not fail the run
  Given IMAGE_PUSH_SCRIPT names a file that does not exist and every build succeeds
  When the script runs with --push
  Then it exits 0
```

```bash
test_missing_push_succeeds() { export IMAGE_PUSH_SCRIPT="$FIXTURE/absent"; release --push; expect_status 0; }
```

**A push script that is not executable stops the run early**

```gherkin
Scenario: A push script that is not executable stops the run early
  Given IMAGE_PUSH_SCRIPT names a file that is not executable
  When the script runs with --push
  Then it exits 1 and nothing is built
```

```bash
test_push_not_executable() { chmod -x "$IMAGE_PUSH_SCRIPT"; release --push; expect_status 1; expect_no_builds; }
```

**A dry run warns about a missing push script**

```gherkin
Scenario: A dry run warns about a missing push script
  Given IMAGE_PUSH_SCRIPT names a file that does not exist
  When the script runs with --dry-run --push
  Then stderr warns that nothing will be pushed
```

```bash
test_dry_run_missing_push() { export IMAGE_PUSH_SCRIPT="$FIXTURE/absent"; release --dry-run --push; expect_stderr 'nothing will be pushed'; }
```

**A dry run lists no push without a push script**

```gherkin
Scenario: A dry run lists no push without a push script
  Given IMAGE_PUSH_SCRIPT names a file that does not exist
  When the script runs with --dry-run --push
  Then stdout has no push line
```

```bash
test_dry_run_no_push_line() { export IMAGE_PUSH_SCRIPT="$FIXTURE/absent"; release --dry-run --push; ! grep -q '^push ' "$LOG/out" || fail listed; }
```

**A dry run rejects a push script that is not executable**

```gherkin
Scenario: A dry run rejects a push script that is not executable
  Given IMAGE_PUSH_SCRIPT names a file that is not executable
  When the script runs with --dry-run --push
  Then it exits 1
```

```bash
test_dry_run_not_executable() { chmod -x "$IMAGE_PUSH_SCRIPT"; release --dry-run --push; expect_status 1; }
```

**A dry run pushes nothing**

```gherkin
Scenario: A dry run pushes nothing
  Given a release with two images
  When the script runs with --dry-run --push
  Then IMAGE_PUSH_SCRIPT is only ever called with --check
```

```bash
test_dry_run_pushes_nothing() { release --dry-run --push; expect_status 0; expect_eq "$(pushes)" ''; }
```

**The overwrite flag is passed to the push script**

```gherkin
Scenario: The overwrite flag is passed to the push script
  Given a release with one image
  When the script runs with --push --overwrite-existing
  Then IMAGE_PUSH_SCRIPT receives --overwrite-existing before the tags
```

```bash
test_overwrite_passed() { release --push --overwrite-existing --pin-rocm amd-10.1.0; [[ "$(pushes)" == '--overwrite-existing registry/'* ]] || fail "$(pushes)"; }
```

**No overwrite flag is passed by default**

```gherkin
Scenario: No overwrite flag is passed by default
  Given a release with one image
  When the script runs with --push
  Then IMAGE_PUSH_SCRIPT does not receive --overwrite-existing
```

```bash
test_overwrite_not_passed() { release --push; ! grep -q -- --overwrite-existing "$LOG/push" || fail passed; }
```

**Each image is checked before the first build**

```gherkin
Scenario: Each image is checked before the first build
  Given a release with two images
  When the script runs with --push
  Then IMAGE_PUSH_SCRIPT is called with --check for both before the first build
```

```bash
test_checked_first() { release --push; expect_eq "$(grep -v matrix "$LOG/events" | awk '{print $1}' | head -3 | paste -sd' ')" 'check check start'; }
```

**A refused check stops the run before building**

```gherkin
Scenario: A refused check stops the run before building
  Given the check of one image fails
  When the script runs with --push
  Then it exits 1 and nothing is built
```

```bash
test_refused_check() { export STUB_CHECK_FAIL=amd-10.1.0; release --push; expect_status 1; expect_no_builds; }
```

**Every refused check is reported**

```gherkin
Scenario: Every refused check is reported
  Given the checks of two images fail
  When the script runs with --push
  Then stderr names both
```

```bash
test_all_refusals() {
    export STUB_CHECK_FAIL='amd-7.14.1 amd-10.1.0'; release --push
    expect_stderr 'Push refused: llamacpp-v0.5.0 amd-7.14.1 amd-gfx1200'; expect_stderr 'Push refused: llamacpp-v0.5.0 amd-10.1.0 amd-gfx1200'
}
```

**The check receives the overwrite flag**

```gherkin
Scenario: The check receives the overwrite flag
  Given a release with one image
  When the script runs with --push --overwrite-existing
  Then IMAGE_PUSH_SCRIPT receives --check --overwrite-existing before the tags
```

```bash
test_check_overwrite() { release --push --overwrite-existing --pin-rocm amd-10.1.0; [[ "$(checks)" == '--check --overwrite-existing registry/'* ]] || fail "$(checks)"; }
```

**A dry run reports a refused check**

```gherkin
Scenario: A dry run reports a refused check
  Given the check of one image fails
  When the script runs with --dry-run --push
  Then it exits 1 naming that image
```

```bash
test_dry_run_refusal() { export STUB_CHECK_FAIL=amd-10.1.0; release --dry-run --push; expect_status 1; expect_stderr 'Push refused: llamacpp-v0.5.0 amd-10.1.0 amd-gfx1200'; }
```

- [ ] **Step 2: Verify red** — `bash tests/test_cicd_release_push.sh`. Expected: the tests that expect a call, warning or report FAIL.
- [ ] **Step 3: Add the push phases:**
  1. With `--push`, before the matrix check: missing push script sets `PUSH_AVAILABLE=no` and warns `Warning: push script <path> does not exist; nothing will be pushed.`; existing but not executable: `check_failed`.
  2. After the shared tag check, when pushing is available: `run_push_script ... yes` for every image; any refusal: `report_images "Push refused"`, exit 1.
  3. The dry run prints `push` lines only when pushing is available.
  4. After the builds, with `--push`: if unavailable, repeat the warning ending `nothing was pushed.`; else if no build failed, `run_push_script ... no` for every image, then `report_images` `Pushed` and `Push failed`, and exit 1 if any failed.
- [ ] **Step 4: Verify green** — same command. Expected: `=== 24 passed, 0 failed ===`
- [ ] **Step 5: Run every suite** — `for suite in tests/test_*.sh; do bash "$suite" || echo "FAILED $suite"; done`. Expected: no `FAILED` line.
- [ ] **Step 6: Commit** both files as "Check and push release images"

---

### Task 9: Documentation

**Files:**
- Create: `docs/release-build-guide.md`
- Modify: `README.md` (section "Building locally")
- Test: `tests/test_cicd_release_docs.sh`

**Interfaces:**
- Consumes: the finished script's `--help` output.

- [ ] **Step 1: Write the failing tests.** The file defines `GUIDE="$SRC/docs/release-build-guide.md"` and `section() { awk -v heading="## $1" '$0 == heading {found=1; next} /^## / {found=0} found' "$GUIDE"; }`.

**The guide documents every flag**

```gherkin
Scenario: The guide documents every flag
  Given the flags the script's --help output lists
  When docs/release-build-guide.md is read
  Then it names each of them
```

```bash
test_guide_flags() {
    local flag
    release --help
    for flag in $(grep -oE -- '--[a-z-]+' "$LOG/out" | sort -u); do grep -qF -- "$flag" "$GUIDE" || fail "$flag"; done
}
```

**The guide documents the exit statuses**

```gherkin
Scenario: The guide documents the exit statuses
  Given docs/release-build-guide.md
  When its exit status table is read
  Then it has rows for 0, 1 and 2
```

```bash
test_guide_statuses() { expect_eq "$(section 'Exit status' | grep -cE '^\| (0|1|2) ')" 3; }
```

**The guide documents the matrix hook contract**

```gherkin
Scenario: The guide documents the matrix hook contract
  Given docs/release-build-guide.md
  When its matrix hook section is read
  Then it gives MATRIX_SCRIPT, the three parameters and the meanings of statuses 0 and 3
```

```bash
test_guide_matrix() {
    local text
    for text in MATRIX_SCRIPT --llamacpp --rocm --arch '| 0 |' '| 3 |'; do section 'Matrix hook' | grep -qF -- "$text" || fail "$text"; done
}
```

**The guide documents the push script contract**

```gherkin
Scenario: The guide documents the push script contract
  Given docs/release-build-guide.md
  When its push script section is read
  Then it gives IMAGE_PUSH_SCRIPT, --check and --overwrite-existing
```

```bash
test_guide_push() {
    local text
    for text in IMAGE_PUSH_SCRIPT --check --overwrite-existing; do section 'Push script' | grep -qF -- "$text" || fail "$text"; done
}
```

**The guide documents which tags may be overwritten**

```gherkin
Scenario: The guide documents which tags may be overwritten
  Given docs/release-build-guide.md
  When its push script section is read
  Then it says latest and -dev tags may always be overwritten
```

```bash
test_guide_overwrite_rule() { section 'Push script' | grep -qF '`latest` and `-dev` tags may always be overwritten' || fail missing; }
```

**The README links the guide**

```gherkin
Scenario: The README links the guide
  Given README.md
  When its links are read
  Then one points to docs/release-build-guide.md
```

```bash
test_readme_link() { grep -qF '](docs/release-build-guide.md)' "$SRC/README.md" || fail missing; }
```

- [ ] **Step 2: Verify red** — `bash tests/test_cicd_release_docs.sh`. Expected: all FAIL.
- [ ] **Step 3: Write `docs/release-build-guide.md`** from the spec and the finished script, each paragraph on one line, with these `##` sections:
  - `Usage`: what the script does, the command line, a table of flags, and the dry run, build all and pinned examples.
  - `Order of work`: the numbered phases, and that editing files or switching branches during a run is unsupported.
  - `Exit status`: a table with a row each for 0, 1 and 2.
  - `Matrix hook`: `MATRIX_SCRIPT`, the call, a table of statuses 0, 3 and other, and that the default is a stub that approves everything.
  - `Push script`: `IMAGE_PUSH_SCRIPT`, the call, `--check`, `--overwrite-existing`, the refusal rule including the sentence "`latest` and `-dev` tags may always be overwritten", that a missing script only warns, that the default is a stub that pushes nothing (the real one is issue #56), and that the caller logs in to the registry first.
  - `Tests`: the `tests/test_cicd_release_*.sh` suites, none of which needs Docker or a GPU.
- [ ] **Step 4: Add one sentence to README.md** under "Building locally": `To build every image of a release, see the [release build guide](docs/release-build-guide.md).`
- [ ] **Step 5: Verify green** — same command, expected `=== 6 passed, 0 failed ===`; then `bash tests/test_docs.sh`, expected `0 failed`.
- [ ] **Step 6: Commit** the three files as "Document the release build script"

---

### Task 10: Review findings

**Files:**
- Modify: `.cicd/scripts/build-release-images.sh`, `.cicd/scripts/release-images.sh`, `.cicd/scripts/release-arguments.sh`, `docs/release-build-guide.md`, `tests/cicd_release_lib.sh`
- Test: the `tests/test_cicd_release_*.sh` file named above each group

**Interfaces:**
- Changes: `resolve_image_tags` fails on a `--tag` line without exactly two fields; `apply_pin` rejects a value starting with `-`; the entry script reports `Pushed:`, `Push failed:` and `Not confirmed:` when it exits during the pushes.

- [ ] **Step 1: Extend the fixture.** In the build stub, `STUB_SPACED_TAG=1` prints the tag line as `--tag $image :1.2.0-dev`. In the push stub, a call without `--check` whose arguments contain `$STUB_PUSH_INTERRUPT` (when set) runs `kill -INT "$PPID"; sleep 0.2; exit 1`. The three stubs' `cat > /dev/null` becomes `cat >> "$LOG/stdin"`, and `new_fixture` creates an empty `$LOG/stdin` and exports `STUB_SPACED_TAG=0 STUB_PUSH_INTERRUPT=`.
- [ ] **Step 2: Write the failing tests**

In `tests/test_cicd_release_combinations.sh`:

**A failing manifest tool stops the run**

```gherkin
Scenario: A failing manifest tool stops the run
  Given the manifest tool prints a value and exits 1
  When list_axis_values runs
  Then it fails
```

```bash
test_manifest_tool_fails() {
    printf '#!/bin/sh\necho amd-10.1.0\nexit 1\n' > "$REPO/scripts/release_manifest_tool.sh"
    library; run list_axis_values amd-rocm ''; expect_status 1
}
```


In `tests/test_cicd_release_images.sh`:

**A malformed tag line is a configuration error**

```gherkin
Scenario: A malformed tag line is a configuration error
  Given build-rocm.sh prints a tag line with a space inside the reference
  When resolve_image_tags runs
  Then it fails
```

```bash
test_malformed_tag_line() { library; export STUB_SPACED_TAG=1; run resolve_image_tags "$COMBINATION"; expect_status 1; }
```


In `tests/test_cicd_release_resolve.sh`:

**Without MATRIX_SCRIPT the default hook is used**

```gherkin
Scenario: Without MATRIX_SCRIPT the default hook is used
  Given MATRIX_SCRIPT is not set
  When the script runs with --dry-run
  Then stderr holds the default hook's warning that no check was done
```

```bash
test_default_hook_used() { unset MATRIX_SCRIPT; release --dry-run; expect_status 0; expect_stderr 'no matrix check was done'; }
```

**A pin followed by a flag is a usage error**

```gherkin
Scenario: A pin followed by a flag is a usage error
  Given a release with one image
  When the script runs with --pin-rocm --push
  Then it exits 2 with usage on stderr
```

```bash
test_pin_followed_by_flag() { release --pin-rocm --push; expect_status 2; expect_stderr Usage; }
```


In `tests/test_cicd_release_build.sh`:

**Hooks and builds receive no input**

```gherkin
Scenario: Hooks and builds receive no input
  Given data is piped into the script and the hooks and builds read standard input
  When the script runs with --push
  Then they receive nothing
```

```bash
test_children_get_no_input() {
    export STUB_READ_STDIN=1; printf 'data\n' | "$RELEASE" --push > "$LOG/out" 2> "$LOG/err"
    expect_eq "$(cat "$LOG/stdin")" ''
}
```

**An interrupt is not counted as a failed build**

```gherkin
Scenario: An interrupt is not counted as a failed build
  Given the first of two builds is interrupted with SIGINT
  When the script runs
  Then stderr reports no failed build
```

```bash
test_interrupt_not_a_failure() { export STUB_INTERRUPT=amd-7.14.1; release_with_signals; ! grep -q 'Build failed' "$LOG/err" || fail counted; }
```


In `tests/test_cicd_release_push.sh`:

**Without IMAGE_PUSH_SCRIPT the default push script is used**

```gherkin
Scenario: Without IMAGE_PUSH_SCRIPT the default push script is used
  Given IMAGE_PUSH_SCRIPT is not set
  When the script runs with --push
  Then stderr holds the default script's message that nothing was pushed
```

```bash
test_default_push_used() { unset IMAGE_PUSH_SCRIPT; release --push; expect_status 0; expect_stderr 'no push script is configured'; }
```

**The default push script is not reported missing**

```gherkin
Scenario: The default push script is not reported missing
  Given IMAGE_PUSH_SCRIPT is not set
  When the script runs with --push
  Then stderr does not say the push script does not exist
```

```bash
test_default_push_present() { unset IMAGE_PUSH_SCRIPT; release --push; ! grep -q 'does not exist' "$LOG/err" || fail warned; }
```

**An interrupted push run names the pushed images**

```gherkin
Scenario: An interrupted push run names the pushed images
  Given the second of three pushes is interrupted
  When the script runs with --push
  Then stderr lists the first image as pushed
```

```bash
test_interrupted_push_pushed() {
    write_manifest llamacpp-v0.5.0 'amd-7.14.1 amd-10.1.0 amd-10.2.0' amd-gfx1200; export STUB_PUSH_INTERRUPT=amd-10.1.0
    release_with_signals --push; expect_status 1; expect_stderr 'Pushed: llamacpp-v0.5.0 amd-7.14.1 amd-gfx1200'
}
```

**An interrupted push run names the unconfirmed images**

```gherkin
Scenario: An interrupted push run names the unconfirmed images
  Given the second of three pushes is interrupted
  When the script runs with --push
  Then stderr lists the second and third images as not confirmed
```

```bash
test_interrupted_push_unconfirmed() {
    write_manifest llamacpp-v0.5.0 'amd-7.14.1 amd-10.1.0 amd-10.2.0' amd-gfx1200; export STUB_PUSH_INTERRUPT=amd-10.1.0
    release_with_signals --push
    expect_stderr 'Not confirmed: llamacpp-v0.5.0 amd-10.1.0 amd-gfx1200'; expect_stderr 'Not confirmed: llamacpp-v0.5.0 amd-10.2.0 amd-gfx1200'
}
```


In `tests/test_cicd_release_docs.sh`:

**The guide names the signals that give status 1**

```gherkin
Scenario: The guide names the signals that give status 1
  Given docs/release-build-guide.md
  When its exit status section is read
  Then it names INT and TERM
```

```bash
test_guide_signals() { section 'Exit status' | grep -q 'INT' && section 'Exit status' | grep -q 'TERM' || fail missing; }
```

**The guide names the yq requirement**

```gherkin
Scenario: The guide names the yq requirement
  Given docs/release-build-guide.md
  When it is read
  Then it says yq v4 is required
```

```bash
test_guide_yq() { grep -qF 'yq\` v4' "$GUIDE" || grep -qF 'yq v4' "$GUIDE" || fail missing; }
```

**The guide says how hook input and output are handled**

```gherkin
Scenario: The guide says how hook input and output are handled
  Given docs/release-build-guide.md
  When it is read
  Then it says hooks get no standard input and their standard output goes to stderr
```

```bash
test_guide_hook_streams() { grep -qF 'no standard input' "$GUIDE" && grep -qF 'sent to stderr' "$GUIDE" || fail missing; }
```

- [ ] **Step 3: Verify red** — run each file. Expected FAIL: the malformed tag line, the pin followed by a flag, both interrupted push tests and the three guide tests. The other six cover behaviour that already works, so prove each by temporarily removing what it guards (the default path, the `< /dev/null`, the `INT` trap, the manifest tool's status check), seeing it fail, and restoring.
- [ ] **Step 4: Implement.** The three function changes above; an `EXIT` trap, set when pushing starts and cleared after the report, that prints the three lists; and the guide's three additions.
- [ ] **Step 5: Verify green** — `for suite in tests/test_*.sh; do bash "$suite" || echo "FAILED $suite"; done`. Expected: no `FAILED` line.
- [ ] **Step 6: Commit** the changed files by name as "Fix the release build review findings"
