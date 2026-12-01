# Issue 16: Ship amd-smi and rocm-smi in the runtime image - Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** Make `amd-smi` available on PATH in the runtime image on both ROCm axes, `rocm-smi` on the 7.14.1 axis, with Python 3.12 installed as a runtime dependency.

**Architecture:** Package names are declared per ROCm axis in the conf files. The Dockerfile's build stage adds the SMI C libraries to the ldd closure so their dependencies ship. The runtime-tree stage copies the SMI Python files from the core tree. The runtime stage installs python3 and symlinks the SMI tools onto PATH. `PYTHON_VERSION` is a Dockerfile build arg with a default of `3.12` for future override.

**Tech Stack:** Docker multi-stage build, bash, shell test scripts.

**Spec:** `docs/superpowers/specs/2026-11-16-issue-16-amd-smi-runtime-design.md`

## Global Constraints

- Python 3.12 everywhere; `PYTHON_VERSION` build arg defaults to `3.12`.
- `AMD_SMI_PACKAGE` and `ROCM_SMI_PACKAGE` are ROCm-axis keys in `build-rocm.sh`'s `KEY_AXIS`.
- Empty `ROCM_SMI_PACKAGE` means the tool is absent on that axis (10.1.0).
- Axis files carry package names only; no shell snippets.
- Every axis file must contain `AMD_SMI_PACKAGE` and `ROCM_SMI_PACKAGE` keys.
- Flavour images (`-profile`, `-debug`) are out of scope (issues #34, #35).

## Review Focus

- An SMI tool on PATH that cannot import its Python module at runtime (the Python files are not copied, or the module path is wrong).
- A symlink in the runtime image that points to a core-tree path that was not copied.
- `rocm-smi` silently present on 10.1.0 because the conditional copy did not check for an empty package name.
- `build-rocm.sh` rejecting a valid axis file because the new keys are not in `KEY_AXIS`.
- The closure not including `libamd_smi.so`'s sysdeps, so the tool starts but fails to load its library.

---

### Task 1: Add SMI package keys to the ROCm axis files

**Files:**
- Modify: `conf/amd-7.14.1.env`
- Modify: `conf/amd-10.1.0.env`

- [ ] **Step 1: Add the keys to both axis files**

Append to `conf/amd-7.14.1.env`:
```
# SMI tool packages. amd-smi is always present; rocm-smi is legacy and is
# absent on 10.1.0 and later.
AMD_SMI_PACKAGE=amdrocm-amdsmi7.14
ROCM_SMI_PACKAGE=amdrocm-base7.14
```

Append to `conf/amd-10.1.0.env`:
```
# SMI tool packages. amd-smi is always present; rocm-smi is legacy and is
# absent on 10.1.0 and later.
AMD_SMI_PACKAGE=amdrocm-amdsmi10.1
ROCM_SMI_PACKAGE=
```

- [ ] **Step 2: Verify build-rocm.sh dry-run still passes**

Run: `./build-rocm.sh --dry-run 2>&1 | tail -5`
Expected: no error about unknown keys.

- [ ] **Step 3: Commit**

```bash
git add conf/amd-7.14.1.env conf/amd-10.1.0.env
git commit -m "Add SMI package keys to the ROCm axis files"
```

---

### Task 2: Register the new keys in build-rocm.sh

**Files:**
- Modify: `build-rocm.sh:44-58` (KEY_AXIS map)

**Interfaces:**
- Produces: `AMD_SMI_PACKAGE` and `ROCM_SMI_PACKAGE` as recognized ROCm-axis keys.

- [ ] **Step 1: Add entries to KEY_AXIS**

In the `KEY_AXIS` associative array, after `[ROCM_CORE_DIR]=rocm`, add:
```
    [AMD_SMI_PACKAGE]=rocm
    [ROCM_SMI_PACKAGE]=rocm
```

- [ ] **Step 2: Verify dry-run passes with both axes**

Run: `ROCM_BASE=rocm/dev-ubuntu-24.04:7.14.1-full ROCM_CORE_DIR=/opt/rocm/core-7.14 ./build-rocm.sh --dry-run 2>&1 | tail -3`
Expected: no error.

Run: `ROCM_BASE=rocm/dev-ubuntu-24.04:10.1.0-full ROCM_CORE_DIR=/opt/rocm/core-10.1 ./build-rocm.sh --dry-run 2>&1 | tail -3`
Expected: no error.

- [ ] **Step 3: Commit**

```bash
git add build-rocm.sh
git commit -m "Register AMD_SMI_PACKAGE and ROCM_SMI_PACKAGE as ROCm-axis keys"
```

---

### Task 3: Add build args to Dockerfile.rocm

**Files:**
- Modify: `Dockerfile.rocm:19-40` (global ARGs)
- Modify: `Dockerfile.rocm:75-92` (build stage ARGs)
- Modify: `Dockerfile.rocm:195-200` (runtime-tree stage ARGs)
- Modify: `Dockerfile.rocm:248-256` (runtime stage)

**Interfaces:**
- Produces: `PYTHON_VERSION` (default `3.12`), `AMD_SMI_PACKAGE`, `ROCM_SMI_PACKAGE` as Docker build args.

- [ ] **Step 1: Add global ARGs**

After `ARG ROCM_CORE_DIR=/opt/rocm/core-10.1`, add:
```dockerfile
ARG PYTHON_VERSION=3.12
ARG AMD_SMI_PACKAGE
ARG ROCM_SMI_PACKAGE
```

- [ ] **Step 2: Re-declare in build stage**

In the build stage (after `ARG ROCM_CORE_DIR`), add:
```dockerfile
ARG PYTHON_VERSION
ARG AMD_SMI_PACKAGE
ARG ROCM_SMI_PACKAGE
```

- [ ] **Step 3: Re-declare in runtime-tree stage**

In the runtime-tree stage (after `ARG ROCM_CORE_DIR`), add:
```dockerfile
ARG AMD_SMI_PACKAGE
ARG ROCM_SMI_PACKAGE
```

- [ ] **Step 4: Re-declare in runtime stage**

In the runtime stage, after `FROM ubuntu:24.04 AS runtime`, add:
```dockerfile
ARG PYTHON_VERSION
ARG ROCM_CORE_DIR
ARG AMD_SMI_PACKAGE
ARG ROCM_SMI_PACKAGE
```

- [ ] **Step 5: Verify the Dockerfile builds (at least the ARG validation)**

Run: `./build-rocm.sh --dry-run 2>&1 | tail -3`
Expected: no error about missing ARGs.

- [ ] **Step 6: Commit**

```bash
git add Dockerfile.rocm
git commit -m "Add PYTHON_VERSION, AMD_SMI_PACKAGE, ROCM_SMI_PACKAGE build args"
```

---

### Task 4: Include SMI C libraries in the closure

**Files:**
- Modify: `Dockerfile.rocm:156-175` (closure computation)

**Interfaces:**
- Consumes: `ROCM_CORE_DIR` (already available in build stage).
- Produces: `/opt/closure/paths.txt` now includes `libamd_smi.so` and `librocm_smi64.so` dependencies.

- [ ] **Step 1: Add SMI libraries to the ldd command**

In the closure RUN command, add the SMI libraries to the ldd input list:
```bash
    LD_LIBRARY_PATH=/opt/rocm/lib ldd \
        /src/build/bin/llama \
        /src/build/bin/llama-server \
        /src/build/bin/libggml-hip.so \
        /src/build/bin/*.so \
        /opt/rocm/core-*/lib/libamd_smi.so* \
        $( [ -n "${ROCM_SMI_PACKAGE:-}" ] && echo /opt/rocm/core-*/lib/librocm_smi64.so* ) \
        $( [ -n "${ROCM_SMI_PACKAGE:-}" ] && echo /opt/rocm/core-*/lib/liboam.so* ) \
        2>/dev/null \
```

Note: `libamd_smi.so*` is always present (amd-smi is always shipped). The rocm-smi libraries are only added when `ROCM_SMI_PACKAGE` is non-empty.

- [ ] **Step 2: Commit**

```bash
git add Dockerfile.rocm
git commit -m "Include SMI C libraries in the ROCm closure"
```

---

### Task 5: Copy SMI Python files in the runtime-tree stage

**Files:**
- Modify: `Dockerfile.rocm:221-238` (runtime-tree RUN command)

**Interfaces:**
- Consumes: `ROCM_CORE_DIR`, `AMD_SMI_PACKAGE`, `ROCM_SMI_PACKAGE`.
- Produces: `/runtime/rocm` now includes SMI Python files and symlinks.

- [ ] **Step 1: Add copy commands for SMI files**

After the GPU kernel copy block (after the `fi` that checks for GPU blobs), add:
```bash
    # Copy the SMI tool files from the core tree. amd-smi is always present;
    # rocm-smi is legacy and may be absent on some axes.
    mkdir -p /runtime/rocm/core-*/bin /runtime/rocm/core-*/libexec /runtime/rocm/core-*/share 2>/dev/null || true; \
    cp -a "${ROCM_CORE_DIR}/bin/amd-smi" "/runtime/rocm/${ROCM_CORE_DIR#/opt/}/bin/" 2>/dev/null || true; \
    cp -a "${ROCM_CORE_DIR}/libexec/amdsmi_cli" "/runtime/rocm/${ROCM_CORE_DIR#/opt/}/libexec/" 2>/dev/null || true; \
    cp -a "${ROCM_CORE_DIR}/share/amd_smi" "/runtime/rocm/${ROCM_CORE_DIR#/opt/}/share/" 2>/dev/null || true; \
    if [ -n "${ROCM_SMI_PACKAGE:-}" ]; then \
        cp -a "${ROCM_CORE_DIR}/bin/rocm-smi" "/runtime/rocm/${ROCM_CORE_DIR#/opt/}/bin/" 2>/dev/null || true; \
        cp -a "${ROCM_CORE_DIR}/libexec/rocm_smi" "/runtime/rocm/${ROCM_CORE_DIR#/opt/}/libexec/" 2>/dev/null || true; \
    fi; \
```

Note: The `cp -a` preserves symlinks. The `${ROCM_CORE_DIR#/opt/}` strips `/opt/` to get the relative path under `/runtime/rocm`.

- [ ] **Step 2: Commit**

```bash
git add Dockerfile.rocm
git commit -m "Copy SMI tool files in the runtime-tree stage"
```

---

### Task 6: Install python3 and create SMI symlinks in the runtime stage

**Files:**
- Modify: `Dockerfile.rocm:253-255` (runtime apt-get install)
- Modify: `Dockerfile.rocm:259-260` (after COPY --from=runtime-tree)

**Interfaces:**
- Consumes: `PYTHON_VERSION`, `ROCM_CORE_DIR`, `ROCM_SMI_PACKAGE`.
- Produces: `python3` on PATH, `amd-smi` and `rocm-smi` on PATH via symlinks.

- [ ] **Step 1: Add python3 to the runtime apt-get install**

Change:
```dockerfile
RUN apt-get update && apt-get install -y --no-install-recommends \
        libgomp1 curl ffmpeg ca-certificates \
    && rm -rf /var/lib/apt/lists/*
```
To:
```dockerfile
RUN apt-get update && apt-get install -y --no-install-recommends \
        libgomp1 curl ffmpeg ca-certificates python3 \
    && rm -rf /var/lib/apt/lists/*
```

- [ ] **Step 2: Add symlink creation after the COPY --from=runtime-tree**

After `COPY --from=runtime-tree /runtime/rocm /opt/rocm`, add:
```dockerfile
# Make the SMI tools available on PATH. They live under the versioned core
# tree, which is not on PATH by default.
RUN ln -sf "${ROCM_CORE_DIR}/bin/amd-smi" /usr/local/bin/amd-smi && \
    if [ -n "${ROCM_SMI_PACKAGE:-}" ] && [ -f "${ROCM_CORE_DIR}/bin/rocm-smi" ]; then \
        ln -sf "${ROCM_CORE_DIR}/bin/rocm-smi" /usr/local/bin/rocm-smi; \
    fi
```

- [ ] **Step 3: Commit**

```bash
git add Dockerfile.rocm
git commit -m "Install python3 and symlink SMI tools onto PATH in runtime stage"
```

---

### Task 7: Add axis file validation tests

**Files:**
- Modify: `tests/test_build_args.sh`

**Interfaces:**
- Consumes: conf files.
- Produces: test assertions that axis files contain AMD_SMI_PACKAGE and ROCM_SMI_PACKAGE.

- [ ] **Step 1: Add test assertions for SMI keys**

After the existing `conf_key` calls for ROCM_CORE_DIR, add:
```bash
EXPECTED_AMD_SMI_PACKAGE_714="$(conf_key amd-7.14.1.env AMD_SMI_PACKAGE)"
EXPECTED_ROCM_SMI_PACKAGE_714="$(conf_key amd-7.14.1.env ROCM_SMI_PACKAGE)"
EXPECTED_AMD_SMI_PACKAGE_1010="$(conf_key amd-10.1.0.env AMD_SMI_PACKAGE)"
EXPECTED_ROCM_SMI_PACKAGE_1010="$(conf_key amd-10.1.0.env ROCM_SMI_PACKAGE)"
```

Add test assertions:
```bash
if [ -n "$EXPECTED_AMD_SMI_PACKAGE_714" ]; then note_pass "amd-7.14.1.env sets AMD_SMI_PACKAGE"
else note_fail "amd-7.14.1.env is missing AMD_SMI_PACKAGE"; fi

if [ -n "$EXPECTED_AMD_SMI_PACKAGE_1010" ]; then note_pass "amd-10.1.0.env sets AMD_SMI_PACKAGE"
else note_fail "amd-10.1.0.env is missing AMD_SMI_PACKAGE"; fi
```

- [ ] **Step 2: Run the tests**

Run: `bash tests/test_build_args.sh 2>&1 | tail -10`
Expected: all pass.

- [ ] **Step 3: Commit**

```bash
git add tests/test_build_args.sh
git commit -m "Test that ROCm axis files declare SMI package keys"
```

---

### Task 8: Add Dockerfile inspection test for SMI and Python

**Files:**
- Create: `tests/test_smi_runtime.sh`

**Interfaces:**
- Consumes: `Dockerfile.rocm`.
- Produces: test assertions that the Dockerfile contains the required ARGs and install steps.

- [ ] **Step 1: Write the test**

```bash
#!/usr/bin/env bash
set -uo pipefail
HERE="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
DOCKERFILE="$HERE/../Dockerfile.rocm"
PASS=0; FAIL=0
note_pass() { PASS=$((PASS+1)); printf '  ok   %s\n' "$1"; }
note_fail() { FAIL=$((FAIL+1)); printf '  FAIL %s\n' "$1"; }

# ARG declarations
for arg in PYTHON_VERSION AMD_SMI_PACKAGE ROCM_SMI_PACKAGE; do
    if grep -q "ARG $arg" "$DOCKERFILE"; then note_pass "Dockerfile declares ARG $arg"
    else note_fail "Dockerfile missing ARG $arg"; fi
done

# python3 in runtime stage
if grep -q "python3" "$DOCKERFILE"; then note_pass "runtime stage installs python3"
else note_fail "runtime stage does not install python3"; fi

# SMI symlinks
if grep -q "ln -sf.*amd-smi" "$DOCKERFILE"; then note_pass "runtime stage symlinks amd-smi"
else note_fail "runtime stage does not symlink amd-smi"; fi

printf '=== %d passed, %d failed ===\n' "$PASS" "$FAIL"
[ "$FAIL" -eq 0 ]
```

- [ ] **Step 2: Run the test**

Run: `bash tests/test_smi_runtime.sh`
Expected: all pass.

- [ ] **Step 3: Commit**

```bash
git add tests/test_smi_runtime.sh
git commit -m "Add Dockerfile inspection test for SMI runtime requirements"
```

---

### Task 9: Self-review and verify

- [ ] **Step 1: Run all existing tests**

Run: `bash tests/test_build_args.sh 2>&1 | tail -3`
Expected: all pass.

Run: `bash tests/test_smi_runtime.sh 2>&1 | tail -3`
Expected: all pass.

- [ ] **Step 2: Review the diff**

Run: `git diff main --stat` (or the appropriate base)
Expected: changes are limited to conf files, build-rocm.sh, Dockerfile.rocm, and tests.

- [ ] **Step 3: Commit any remaining changes**

If there are uncommitted changes, commit them. Otherwise, done.
