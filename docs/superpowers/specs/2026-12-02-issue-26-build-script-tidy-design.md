# Build script tidy (issue #26) design

## Intent

`build-rocm.sh` sits at the repository root beside `Dockerfile.rocm`, and it caches fetched llama.cpp sources in `llama.cpp/<tag>` at the root. Neither location matches the workspace's conventions: scripts belong in `scripts/`, and scratch files belong in `.tmp/`, which is already gitignored. This change moves the script and the Dockerfile to their homes, moves the source cache into `.tmp/`, and removes the leftover root cache.

## Goals

- The build script lives at `scripts/build-rocm.sh`.
- The Dockerfile lives at `src/docker/Dockerfile.rocm`.
- Fetched llama.cpp sources are cached at `.tmp/llama.cpp/<llama.cpp-version>`, defined in one place.
- `--source` behaves exactly as before.
- Every reference to the old locations is updated.
- The local `llama.cpp/` folder is deleted.

## Non-goals

- No change to the script's argument handling, axis ownership rules, dry-run output, or tag composition.
- No trimming of the script's comments or internal validation. That is a separate, larger change.
- No change to the Dockerfile's contents.

## Constraints

- The 134 passing checks in `tests/test_build_args.sh` must keep passing. The 7 existing `is_dev` tag failures are out of scope.
- The build context stays the llama.cpp source tree. The Dockerfile is passed by absolute path, as it is today.
- Git-tracked files move with `git mv`. The `llama.cpp/` folder is untracked and gitignored, so it is removed with a plain delete.

## Approaches

1. **Chosen: move the script and Dockerfile, move the cache, update references.** This is the issue's stated direction, plus the Dockerfile move the user asked for.
2. Rejected: move only the script and cache, leaving the Dockerfile at the root. This leaves the root holding one build file, which the user ruled out.
3. Rejected: also trim the script's comments and validation. This is a larger change that touches behaviour the tests check, and it is not what the issue asks for.

## Design

### Path resolution

`scripts/build-rocm.sh` derives two paths from its own location:

- `ROOT_DIR` is the parent of `SCRIPT_DIR`.
- `DOCKERFILE_PATH` is `$ROOT_DIR/src/docker/Dockerfile.rocm`. It is used in the key check (currently lines 277–284), the `-f` argument (line 539), and the error messages that name it.
- The manifest tool moves from `$SCRIPT_DIR/scripts/release_manifest_tool.sh` to `$SCRIPT_DIR/release_manifest_tool.sh` (line 364).
- The source cache is `$ROOT_DIR/.tmp/llama.cpp/$llama_tag`. The `mkdir` and the clone use the same parent.

Only these paths depend on the script's location. The rest of the script uses paths relative to the resolved files.

### Source cache

`ensure_source_context` keeps its current behaviour: reuse a valid cached checkout, clear an invalid one, clone when missing, and die with a message on clone failure. Only the cache root changes, from `llama.cpp/` to `.tmp/llama.cpp/`.

### Ignore rules

`.gitignore` drops the `llama.cpp/*` entry and its comment. `.tmp/` already covers the new cache.

### References

Update these to the new paths:

- `tests/test_build_args.sh`: the `SCRIPT` variable (line 9), the tree copy (line 590), and the direct invocations (lines 595, 819, 836). The copy must include `src/docker/` and `scripts/`.
- `tests/test_healthcheck.sh`: comments at lines 6, 46, 82.
- `tests/test_build_stage.sh`, `tests/test_runtime_stage.sh`, `tests/test_smi_runtime.sh`, `tests/test_contributing.sh`: any path to `Dockerfile.rocm` or `build-rocm.sh`.
- `Dockerfile.rocm` comments at lines 12 and 78: mention `build-rocm.sh`. Update the name only if the path changes.
- `README.md` lines 22–24.
- `docs/local-build-guide.md` lines 10, 20, 28. Line 10 currently says `llama.cpp/<tag>/`. It becomes `.tmp/llama.cpp/<tag>/`, matching line 109.
- `CONTRIBUTING.md` line 27 names `build-rocm.sh`.

### Local cleanup

The local `llama.cpp/` folder (665 MB, holding `v0.5.0`, `v0.8.0`, `v1.1.0`) is deleted. Nothing tracked depends on it.

### Image version

The Dockerfile's contents do not change, so `release_version` does not iterate under the rule in `CONTRIBUTING.md` line 27. This is the design's call. It is listed so the reviewer can check it.

## Gherkin acceptance criteria

### Script location

Scenario: the build script exists at its new path
```gherkin
Scenario: the build script is at scripts/build-rocm.sh
  Given a checkout of this branch
  When the repository files are listed
  Then scripts/build-rocm.sh exists
  And build-rocm.sh does not exist at the repository root
```

### Dockerfile location

Scenario: the Dockerfile is at its new path
```gherkin
Scenario: the Dockerfile is at src/docker/Dockerfile.rocm
  Given a checkout of this branch
  When the repository files are listed
  Then src/docker/Dockerfile.rocm exists
  And Dockerfile.rocm does not exist at the repository root
```

Scenario: the Dockerfile content is unchanged by the move
```gherkin
Scenario: the moved Dockerfile is byte-identical to the original
  Given the Dockerfile.rocm at the previous commit
  When it is compared with src/docker/Dockerfile.rocm
  Then the two files are identical
```

### Dockerfile use

Scenario: a build passes the moved Dockerfile to docker
```gherkin
Scenario: docker build receives the Dockerfile from src/docker
  Given a stubbed docker on PATH and a valid configuration set
  And a supplied --source tree
  When scripts/build-rocm.sh runs without --dry-run
  Then the docker build call includes -f <repo-root>/src/docker/Dockerfile.rocm
```

Scenario: the key check reads the moved Dockerfile
```gherkin
Scenario: an unknown llama.cpp key is accepted when the moved Dockerfile declares its ARG
  Given a llama.cpp version file with a key that src/docker/Dockerfile.rocm declares as an ARG
  When scripts/build-rocm.sh runs with --dry-run
  Then the key is passed as a build argument
```

Scenario: the key check fails clearly when the Dockerfile is missing
```gherkin
Scenario: a missing Dockerfile is reported at its new path
  Given src/docker/Dockerfile.rocm is absent
  When scripts/build-rocm.sh runs with --dry-run
  Then the script exits non-zero
  And the error names src/docker/Dockerfile.rocm
```

### Source cache

Scenario: a fresh build clones into the new cache
```gherkin
Scenario: an omitted --source clones into .tmp/llama.cpp/<tag>
  Given no cached checkout exists for the resolved llama.cpp tag
  And a stubbed git clone is on PATH
  When scripts/build-rocm.sh runs without --source
  Then git clone targets <repo-root>/.tmp/llama.cpp/<tag>
```

Scenario: a valid cached checkout is reused
```gherkin
Scenario: a valid cached checkout is reused without cloning
  Given .tmp/llama.cpp/<tag> contains a .git directory and the upstream Dockerfile
  When scripts/build-rocm.sh runs without --source
  Then git clone is not invoked
  And the build context is .tmp/llama.cpp/<tag>
```

Scenario: an unusable cached checkout is replaced
```gherkin
Scenario: an invalid cached checkout is removed before cloning
  Given .tmp/llama.cpp/<tag> exists without a .git directory
  When scripts/build-rocm.sh runs without --source
  Then the directory is removed
  And git clone targets .tmp/llama.cpp/<tag>
```

Scenario: a failed clone stops the build with a clear message
```gherkin
Scenario: a failed clone names the tag and repository
  Given git clone fails for the resolved tag
  When scripts/build-rocm.sh runs without --source
  Then the script exits non-zero
  And the error names the llama.cpp tag and the repository URL
```

Scenario: a supplied --source ignores the cache
```gherkin
Scenario: --source skips the cache entirely
  Given a valid --source tree and no .tmp/llama.cpp directory
  When scripts/build-rocm.sh runs with --source
  Then git clone is not invoked
  And .tmp/llama.cpp is not created
```

Scenario: the cache location does not depend on the working directory
```gherkin
Scenario: running from another directory still uses the repository's cache
  Given the script is invoked from /tmp with an absolute path to scripts/build-rocm.sh
  When it runs without --source
  Then git clone targets <repo-root>/.tmp/llama.cpp/<tag>
```

### Ignore rules and cleanup

Scenario: the root llama.cpp ignore entry is removed
```gherkin
Scenario: .gitignore no longer lists llama.cpp/
  Given the branch after the change
  When .gitignore is read
  Then it contains no llama.cpp/* entry
  And it still contains .tmp/
```

Scenario: the local root cache is deleted
```gherkin
Scenario: the local llama.cpp/ folder is absent
  Given the branch after the change is checked out locally
  When the repository root is listed
  Then no llama.cpp directory exists
```

### References

Scenario: the README names the new script path
```gherkin
Scenario: README.md refers to scripts/build-rocm.sh
  Given README.md on the branch
  When it is searched for the script name
  Then every reference is scripts/build-rocm.sh
  And no reference is a bare build-rocm.sh at the root
```

Scenario: the local build guide names the new cache path
```gherkin
Scenario: docs/local-build-guide.md caches under .tmp/llama.cpp
  Given docs/local-build-guide.md on the branch
  When the cache location is read
  Then it says .tmp/llama.cpp/<tag>/
  And it does not say llama.cpp/<tag>/
```

Scenario: no test refers to the old paths
```gherkin
Scenario: test scripts reference only the new paths
  Given the tests directory on the branch
  When it is searched for build-rocm.sh and Dockerfile.rocm
  Then every match is scripts/build-rocm.sh or src/docker/Dockerfile.rocm
```

### Regression

Scenario: the existing argument tests still pass
```gherkin
Scenario: tests/test_build_args.sh reports the same passing count
  Given the branch after the change
  When tests/test_build_args.sh runs
  Then 134 checks pass
  And the 7 existing is_dev tag checks are the only failures
```

## What's left to the builder

- Exact text of the README and guide edits, provided every reference is updated.
- Whether `ROOT_DIR` is derived from `SCRIPT_DIR` in one line or through a helper, provided the paths above result.
- The order of the `git mv` and file edits, provided the commit is cohesive.
