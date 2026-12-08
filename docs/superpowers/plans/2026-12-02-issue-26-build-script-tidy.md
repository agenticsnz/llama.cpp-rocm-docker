# Build script tidy (issue #26) Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** Move `build-rocm.sh` to `scripts/`, move `Dockerfile.rocm` to `src/docker/`, move the llama.cpp source cache to `.tmp/llama.cpp/<tag>`, and update every reference to the old paths.

**Architecture:** The script resolves `ROOT_DIR` as the parent of its own directory and derives the Dockerfile, manifest tool and cache paths from it. Each task starts with a failing test that names the new location, then moves the code to satisfy it.

**Tech Stack:** Bash, Docker CLI (stubbed in tests), git, the existing `tests/*.sh` harness.

**Spec:** `docs/superpowers/specs/2026-12-02-issue-26-build-script-tidy-design.md`

## Global Constraints

- The Dockerfile content is unchanged by the move. The UI pin in Task 5 is the only later change to it, and `release_version` stays `1.2.0` because the release is a dev build.
- `--source` behaviour, argument handling, axis ownership rules, dry-run output and tag composition are unchanged.
- Git-tracked files move with `git mv`. The local `llama.cpp/` folder is untracked and is removed with `rm -rf`.
- Test scratch files go under `.tmp/`, never `/tmp`.
- Every check in `tests/test_build_args.sh` must pass after every task.
- Test names mirror the spec's Gherkin scenario titles.

## Review Focus

1. Invoking the script with a relative path from the repository root (`bash scripts/build-rocm.sh`) still resolves `src/docker/Dockerfile.rocm`. Tested in Task 2.
2. A missing `.tmp/` directory is created before the clone, without error. Tested in Task 3.
3. A cached `.tmp/llama.cpp/<tag>` directory that has `.git` but no upstream Dockerfile is treated as unusable and replaced. Tested in Task 3.

---

### Task 1: Move the Dockerfile to src/docker/

**Files:**
- Create: `tests/test_layout.sh`
- Modify (move): `Dockerfile.rocm` to `src/docker/Dockerfile.rocm` via `git mv`
- Modify: `build-rocm.sh:277`, `build-rocm.sh:278`, `build-rocm.sh:284`, `build-rocm.sh:539`, `build-rocm.sh:38`
- Modify: `tests/test_build_args.sh:590` (tree copy), `tests/test_build_stage.sh`, `tests/test_runtime_stage.sh`, `tests/test_smi_runtime.sh`, `tests/test_healthcheck.sh`, `tests/test_contributing.sh`

**Interfaces:**
- Consumes: none
- Produces: `src/docker/Dockerfile.rocm` is the only Dockerfile path. `build-rocm.sh` reads it as `$ROOT_DIR/src/docker/Dockerfile.rocm`, where `ROOT_DIR` is defined in Task 2.

- [ ] **Step 1: Write the failing layout test**

Create `tests/test_layout.sh` with these checks, using the harness's `note_pass` and `note_fail` helpers:

```bash
# Scenario: the Dockerfile is at src/docker/Dockerfile.rocm
test -f "$SRC/src/docker/Dockerfile.rocm"  -> pass/fail
test ! -e "$SRC/Dockerfile.rocm"           -> pass/fail

# Scenario: the moved Dockerfile is unchanged apart from the HF_UI_VERSION pin (Task 5)
git -C "$SRC" show af52abb:src/docker/Dockerfile.rocm | diff - "$SRC/src/docker/Dockerfile.rocm" | grep '^[<>]' | grep -c '^[<>]'
```

- [ ] **Step 2: Run the test to verify it fails**

Run: `bash tests/test_layout.sh`
Expected: FAIL on "the Dockerfile is at src/docker/Dockerfile.rocm" (file not found).

- [ ] **Step 3: Move the Dockerfile**

Run: `mkdir -p src/docker && git mv Dockerfile.rocm src/docker/Dockerfile.rocm`

Then point each `SCRIPT_DIR`-relative Dockerfile path in `build-rocm.sh` at `src/docker/Dockerfile.rocm`. The script still uses `SCRIPT_DIR` at this point; Task 2 replaces it.

- [ ] **Step 4: Update test references to the Dockerfile**

Change each `Dockerfile.rocm` path in the test files listed above to `src/docker/Dockerfile.rocm`. In `tests/test_build_args.sh:590`, add `src/docker` to the tree copy.

- [ ] **Step 5: Run the tests to verify they pass**

Run: `bash tests/test_layout.sh && bash tests/test_build_args.sh | tail -1`
Expected: layout test reports 0 failures; `tests/test_build_args.sh` reports `0 failed`.

- [ ] **Step 6: Commit**

```bash
git add -A src/docker tests/test_layout.sh build-rocm.sh tests/
git commit -m "Move Dockerfile.rocm to src/docker

Refs #26"
```

---

### Task 2: Move the build script to scripts/ and resolve ROOT_DIR

**Files:**
- Modify (move): `build-rocm.sh` to `scripts/build-rocm.sh` via `git mv`
- Modify: `scripts/build-rocm.sh:38-40` (replace `SCRIPT_DIR` with `ROOT_DIR`), `scripts/build-rocm.sh:364` (manifest tool path)
- Modify: `tests/test_build_args.sh:9` (`SCRIPT` path), `:595`, `:819`, `:836` (direct invocations), `:590` (copy `build-rocm.sh` into `scripts/`)
- Modify: `tests/test_layout.sh` (add script-location checks)

**Interfaces:**
- Consumes: `src/docker/Dockerfile.rocm` from Task 1
- Produces: `ROOT_DIR` (absolute repository root), `DOCKERFILE_PATH` (`$ROOT_DIR/src/docker/Dockerfile.rocm`), `MANIFEST_TOOL` (`$SCRIPT_DIR/release_manifest_tool.sh`). Task 3 reads `ROOT_DIR`.

- [ ] **Step 1: Add the failing location tests**

Append to `tests/test_layout.sh`:

```bash
# Scenario: the build script is at scripts/build-rocm.sh
test -f "$SRC/scripts/build-rocm.sh"   -> pass/fail
test ! -e "$SRC/build-rocm.sh"         -> pass/fail
```

Add a test that runs the script from a relative path and asserts it finds the Dockerfile:

```bash
# Scenario: a relative invocation from the repository root resolves the Dockerfile
cd "$SRC" && bash scripts/build-rocm.sh <four config files> --source . --dry-run
# expect exit 0 and a "-f <SRC>/src/docker/Dockerfile.rocm" line
```

- [ ] **Step 2: Run the tests to verify they fail**

Run: `bash tests/test_layout.sh`
Expected: FAIL on "the build script is at scripts/build-rocm.sh".

- [ ] **Step 3: Move the script and resolve ROOT_DIR**

Run: `mkdir -p scripts && git mv build-rocm.sh scripts/build-rocm.sh`

Replace the `SCRIPT_DIR` definition with two definitions: `SCRIPT_DIR` (the script's own directory) and `ROOT_DIR` (`$SCRIPT_DIR/..`, resolved with `cd ... && pwd`). Use `ROOT_DIR` for the Dockerfile path and for `DOCKERFILE_PATH`. Use `$SCRIPT_DIR/release_manifest_tool.sh` for the manifest tool. Quote every derived path, because the repository path may contain spaces.

- [ ] **Step 4: Update test invocations**

In `tests/test_build_args.sh`, change `SCRIPT` at line 9 to `$SRC/scripts/build-rocm.sh`. In the tree copy at line 590, copy `scripts/` (which now holds the script) and `src/docker/`. Change the direct invocations at lines 595, 819 and 836 to `$tree/scripts/build-rocm.sh` or `$TREE/scripts/build-rocm.sh`.

- [ ] **Step 5: Run the tests to verify they pass**

Run: `bash tests/test_layout.sh && bash tests/test_build_args.sh | tail -1`
Expected: layout test reports 0 failures; `tests/test_build_args.sh` reports `0 failed`.

- [ ] **Step 6: Commit**

```bash
git add -A scripts tests/
git commit -m "Move build script to scripts/ and resolve ROOT_DIR

Refs #26"
```

---

### Task 3: Move the source cache to .tmp/llama.cpp/<tag>

**Files:**
- Modify: `scripts/build-rocm.sh:458-478` (`ensure_source_context`)
- Create: `tests/test_source_cache.sh`

**Interfaces:**
- Consumes: `ROOT_DIR` from Task 2
- Produces: `cached_dir="$ROOT_DIR/.tmp/llama.cpp/$llama_tag"` as the single cache path

- [ ] **Step 1: Write the failing cache tests**

Create `tests/test_source_cache.sh`. Each test is one scenario, using the spec's titles. Stub `git` on `PATH` with a script under `$SRC/.tmp/` that records its arguments to a file and simulates success or failure. Use the existing `copy_tree` and `run_copy` helpers from `tests/test_build_args.sh` as a model.

Scenarios to write, one test each:
- `an omitted --source clones into .tmp/llama.cpp/<tag>`: the recorded `git clone` target is `<ROOT>/.tmp/llama.cpp/<tag>`.
- `a valid cached checkout is reused without cloning`: `.tmp/llama.cpp/<tag>/.git` plus the upstream Dockerfile path from `UPSTREAM_DOCKERFILE_PATH`. Expect no `git clone` call.
- `an invalid cached checkout is removed before cloning`: `.tmp/llama.cpp/<tag>` exists with no `.git`. Expect the directory to be removed and a clone to target it.
- `a failed clone names the tag and repository`: stub `git clone` exits 1. Expect non-zero exit and stderr containing the tag and `https://github.com/ggml-org/llama.cpp.git`.
- `--source skips the cache entirely`: pass `--source`. Expect no clone and no `.tmp/llama.cpp` directory.
- `running from another directory still uses the repository's cache`: invoke with an absolute path from `/` (use a directory under `.tmp/`, not `/tmp`). Expect the clone target under `$SRC/.tmp/llama.cpp/<tag>`.
- `a fresh build creates .tmp when it is absent`: remove `.tmp/llama.cpp` first. Expect the clone to succeed (stub `git` creates the target directory with `.git` and the upstream Dockerfile).

- [ ] **Step 2: Run the tests to verify they fail**

Run: `bash tests/test_source_cache.sh`
Expected: FAIL on the clone-target scenarios, because the script still clones to `llama.cpp/<tag>`.

- [ ] **Step 3: Change the cache root**

In `ensure_source_context`, set `cached_dir="$ROOT_DIR/.tmp/llama.cpp/$llama_tag"` and change the `mkdir -p` to `"$ROOT_DIR/.tmp/llama.cpp"`. Update the comment above the function to name `.tmp/llama.cpp/<tag>` and `ROOT_DIR`. The clear, reuse and die behaviour stays as written.

- [ ] **Step 4: Run the tests to verify they pass**

Run: `bash tests/test_source_cache.sh && bash tests/test_build_args.sh | tail -1`
Expected: cache tests report 0 failures; `tests/test_build_args.sh` reports `0 failed`.

- [ ] **Step 5: Commit**

```bash
git add -A scripts/build-rocm.sh tests/test_source_cache.sh
git commit -m "Cache llama.cpp sources under .tmp

Refs #26"
```

---

### Task 4: Update references, ignore rules and the local cache

**Files:**
- Modify: `.gitignore:7-8` (remove the `llama.cpp/*` entry and its comment)
- Modify: `README.md:22-24`
- Modify: `docs/local-build-guide.md:10`, `:20`, `:28`
- Modify: `CONTRIBUTING.md:27`
- Modify: `scripts/build-rocm.sh` comments at lines 2-3 and 6-7 that name the script's location, if any
- Modify: `tests/test_healthcheck.sh:6`, `:46`, `:82` (comments)
- Modify: `tests/test_layout.sh` (add reference checks)
- Delete (untracked): `llama.cpp/` at the repository root

**Interfaces:**
- Consumes: final paths from Tasks 1 to 3
- Produces: none

- [ ] **Step 1: Write the failing reference tests**

Add to `tests/test_layout.sh`, one check per spec scenario:
- `README.md refers to scripts/build-rocm.sh`: every match of `build-rocm.sh` in `README.md` is preceded by `scripts/`. Use `grep -nE '(^|[^/])build-rocm\.sh'` and expect no output.
- `docs/local-build-guide.md caches under .tmp/llama.cpp`: the file contains `.tmp/llama.cpp/<tag>/` and does not contain `` `llama.cpp/<tag>/` ``.
- `.gitignore no longer lists llama.cpp/`: `grep -q '^llama.cpp/' .gitignore` must fail; `grep -q '^\.tmp/' .gitignore` must pass.
- `no test refers to the old paths`: `grep -rnE '(^|[^/])build-rocm\.sh|(^|[^/])Dockerfile\.rocm' tests/` shows only `scripts/build-rocm.sh` and `src/docker/Dockerfile.rocm` matches.
- `the local llama.cpp/ folder is absent`: `test ! -d "$SRC/llama.cpp"`.

- [ ] **Step 2: Run the tests to verify they fail**

Run: `bash tests/test_layout.sh`
Expected: FAIL on the README, guide, `.gitignore`, test-reference and local-folder checks.

- [ ] **Step 3: Update the references**

Make each change listed under Files. In `docs/local-build-guide.md`, line 10 becomes `` cached under `.tmp/llama.cpp/<tag>/` `` and line 109 stays as it is. In `.gitignore`, remove lines 7 and 8. Keep `.tmp/` on line 6.

- [ ] **Step 4: Delete the local cache**

Run: `rm -rf llama.cpp`

This directory is untracked and gitignored, so no `git rm` is needed. Its contents are the 665 MB of `v0.5.0`, `v0.8.0` and `v1.1.0` checkouts, which the build re-clones into `.tmp/` if needed.

- [ ] **Step 5: Run the full suite to verify it passes**

Run: `bash tests/test_layout.sh && bash tests/test_source_cache.sh && bash tests/test_build_args.sh | tail -1 && bash tests/test_docs.sh | tail -1 && bash tests/test_contributing.sh | tail -1`
Expected: each reports 0 failures; `tests/test_build_args.sh` reports `0 failed`.

- [ ] **Step 6: Commit**

```bash
git add -A .gitignore README.md docs/local-build-guide.md CONTRIBUTING.md scripts tests
git commit -m "Update references to new script and Dockerfile paths

Stop ignoring the removed root llama.cpp/ cache.

Refs #26"
```

---

### Task 5: Pin the UI bundle version through the llama.cpp axis

**Files:**
- Modify: `conf/llamacpp-v0.5.0.env` (add `HF_UI_VERSION=b11146` and the header requirement)
- Modify: `scripts/build-rocm.sh` (`KEY_AXIS` entry for `HF_UI_VERSION`)
- Modify: `src/docker/Dockerfile.rocm` (`ARG HF_UI_VERSION`; cmake environment, set only when non-empty)
- Modify: `tests/test_build_args.sh` (emission check; every version file pins a `bNNNN` tag)
- Modify: `tests/test_layout.sh` (Dockerfile diff check against `af52abb`)
- Modify: `tests/test_build_stage.sh`, `tests/test_runtime_stage.sh` (pass the value to `docker build`)

**Interfaces:**
- Consumes: the llama.cpp axis mapping in `KEY_AXIS` from Task 2
- Produces: `HF_UI_VERSION` as a resolved build argument, read by the Dockerfile's cmake step

- [ ] **Step 1: Write the failing emission check**

In `tests/test_build_args.sh`, assert that a dry run emits `--build-arg HF_UI_VERSION=b11146` for `conf/llamacpp-v0.5.0.env`.

- [ ] **Step 2: Run the test to verify it fails**

Run: `bash tests/test_build_args.sh | grep HF_UI`
Expected: FAIL with "expected line: --build-arg HF_UI_VERSION=b11146".

- [ ] **Step 3: Add the key, the axis mapping and the Dockerfile wiring**

Add `HF_UI_VERSION=b11146` to the version file, `[HF_UI_VERSION]=llamacpp` to `KEY_AXIS`, `ARG HF_UI_VERSION` to the build stage, and prefix the cmake command with `env ${HF_UI_VERSION:+HF_UI_VERSION=${HF_UI_VERSION}}` so an empty value is not exported.

- [ ] **Step 4: Run the tests to verify they pass**

Run: `bash tests/test_build_args.sh | tail -1` and `bash tests/test_layout.sh | tail -1`
Expected: `0 failed` for both.

- [ ] **Step 5: Verify the stage and runtime tests against v0.5.0**

Run: `bash tests/test_build_stage.sh | tail -1` and `bash tests/test_runtime_stage.sh | tail -1`
Expected: the build stage reports 13 passed, 0 failed. The runtime stage builds; its device checks need `/dev/kfd` and `/dev/dri`, so they fail on a host without a GPU and are reported separately.

- [ ] **Step 6: Commit**

```bash
git add conf/llamacpp-v0.5.0.env scripts/build-rocm.sh src/docker/Dockerfile.rocm \
    tests/test_build_args.sh tests/test_layout.sh tests/test_build_stage.sh tests/test_runtime_stage.sh
git commit -m "Pin the llama.cpp v0.5.0 UI bundle through the version file

Refs #26"
```

---

## Self-Review

**1. Spec coverage:** Script location (Task 2), Dockerfile location and identity (Task 1), Dockerfile use and key check (Tasks 1 and 2), source cache clone, reuse, invalid, failed, `--source`, working directory (Task 3), ignore rules and local cleanup (Task 4), references and docs (Tasks 1, 2 and 4), regression count (every task), UI bundle pin (Task 5). All spec scenarios are covered.

**2. Step scan:** Each step names the file, the line range or the scenario, and the expected result. Code bodies are limited to the layout test fragments; the script body is left to the implementer because the signatures and values are fixed by the spec.

**3. Type consistency:** `ROOT_DIR`, `SCRIPT_DIR`, `DOCKERFILE_PATH` and `MANIFEST_TOOL` are defined in Task 2 and used in Task 3. `UPSTREAM_DOCKERFILE_PATH` is an existing variable.

**4. Review Focus:** Each of the five input classes is tied to the task that tests it.

**5. Proportion:** The plan is about the length of the spec and holds no script bodies.

---

**Plan complete and saved to `docs/superpowers/plans/2026-12-02-issue-26-build-script-tidy.md`.** Please review the plan. Which execution approach would you prefer?

- **Subagent-driven**: a fresh subagent implements each task and a fresh reviewer checks it before the next one starts, then a whole-branch review at the end. Most thorough, but costs a fresh context per task and per review.
- **Native**: I implement every task myself in this session, then one fresh reviewer checks the whole branch. Cheapest and fastest, with no independent review until the end.

For this plan I recommend **subagent-driven**, because the four tasks share path and variable names that must stay consistent between tasks, and a mistake in the script move would affect every test. Does the plan capture what you want, and which approach should we use?
