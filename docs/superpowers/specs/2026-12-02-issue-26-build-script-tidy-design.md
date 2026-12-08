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

- Every check in `tests/test_build_args.sh` must pass. The `is_dev` tag expectations were fixed in #42 (commit `fc3fc86`, PR #43).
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
- `CONTRIBUTING.md` names `build-rocm.sh` in its Versioning section.

### Local cleanup

The local `llama.cpp/` folder (665 MB, holding `v0.5.0`, `v0.8.0`, `v1.1.0`) is deleted. Nothing tracked depends on it.

### Image version

The move alone does not change the Dockerfile's contents. The UI fix below does change it, so `release_version` would iterate under the Versioning rule in `CONTRIBUTING.md`, except that `is_dev: true` exempts a dev build. `release_version` therefore stays `1.2.0`. This is the partner's call and is recorded in `CONTRIBUTING.md`.

### UI bundle version

`tools/ui/CMakeLists.txt` in llama.cpp chooses the prebuilt web UI bundle from `HF_UI_VERSION`. When that variable is unset it derives the version from `LLAMA_BUILD_NUMBER`, which upstream sets from the commit count. A shallow clone, which `build-rocm.sh` makes, has a commit count of 1, so the derived version is `b1`. That bundle no longer exists, and the build falls back to `latest`, which lacks the required assets, so the build stops. Tags from v1.1.0 onward read a `bNNNN` build tag on the checked-out commit when the clone is shallow, so they are unaffected. Tags before that (v0.5.0, v1.0.0) are affected.

The fix is a llama.cpp axis key rather than logic in the script:

- `conf/llamacpp-v0.5.0.env` sets `HF_UI_VERSION=b11146`, the `bNNNN` build tag on that release's commit. The key is owned by the llama.cpp axis (`KEY_AXIS`), so it reaches the build as a `--build-arg`.
- `Dockerfile.rocm` declares `ARG HF_UI_VERSION` and passes it to the `cmake` step as an environment variable. An empty value is not exported, so upstream's default applies.
- `tests/test_build_stage.sh` and `tests/test_runtime_stage.sh` pass the same value to their own `docker build`.

Every llama.cpp version file pins this key to a `bNNNN` tag, and `tests/test_build_args.sh` enforces it. The same requirement is recorded in #31's scope.

Why the pin lives in the version file: the value is a property of the llama.cpp release, not of the build machine, so it belongs beside `LLAMA_CPP_VERSION` where a reader changing the release will see it. Why the layout baseline moved: the Dockerfile now changes on purpose, so the move check compares against the moved commit `af52abb` and allows only the `HF_UI_VERSION` lines.

Verified: a scratch copy of `Dockerfile.rocm` with `HF_UI_VERSION=b11146` built the v0.5.0 source to completion (exit 0), downloading the `b11146` bundle. The committed change then passed `tests/test_build_stage.sh` against v0.5.0 (13 passed, 0 failed). Full-history clones were rejected because they download the whole history on every fresh cache to reach the same value. Deriving the value in the script was rejected in favour of the axis key, which keeps the choice visible in the version file.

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
Scenario: the moved Dockerfile differs from the moved original only by the HF_UI_VERSION change
  Given src/docker/Dockerfile.rocm as moved in af52abb
  When it is compared with src/docker/Dockerfile.rocm
  Then the only changed lines are the HF_UI_VERSION ARG and the cmake environment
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

### UI bundle version

Scenario: the llama.cpp axis supplies HF_UI_VERSION to the build
```gherkin
Scenario: a dry run emits HF_UI_VERSION from the llama.cpp version file
  Given conf/llamacpp-v0.5.0.env sets HF_UI_VERSION=b11146
  When scripts/build-rocm.sh runs with --dry-run and the four configuration files
  Then the emitted build arguments include --build-arg HF_UI_VERSION=b11146
```

Scenario: a llama.cpp version file without HF_UI_VERSION emits no such argument
```gherkin
Scenario: a version file without HF_UI_VERSION emits no HF_UI_VERSION build argument
  Given a llama.cpp version file that does not set HF_UI_VERSION
  When scripts/build-rocm.sh runs with --dry-run and that file
  Then the emitted build arguments include no HF_UI_VERSION argument
```

Scenario: the Dockerfile uses the value for the UI step
```gherkin
Scenario: the cmake step sees HF_UI_VERSION from the build argument
  Given src/docker/Dockerfile.rocm declares ARG HF_UI_VERSION
  When the Dockerfile is parsed
  Then the cmake RUN step has HF_UI_VERSION in its environment
```

Scenario: an empty HF_UI_VERSION leaves upstream's default in place
```gherkin
Scenario: an empty HF_UI_VERSION is not exported to cmake
  Given the build argument HF_UI_VERSION is empty
  When the cmake RUN step runs
  Then HF_UI_VERSION is not set in its environment
```

Scenario: the v0.5.0 build completes with the pinned bundle
```gherkin
Scenario: a v0.5.0 build downloads the b11146 bundle and completes
  Given the llama.cpp v0.5.0 source and HF_UI_VERSION=b11146
  When the build stage is built
  Then the UI step downloads b11146
  And the build exits with status 0
```

### Regression

Scenario: the existing argument tests still pass
```gherkin
Scenario: tests/test_build_args.sh reports the same passing count
  Given the branch after the change
  When tests/test_build_args.sh runs
  Then every check passes
  And no check fails
```

## What's left to the builder

- Exact text of the README and guide edits, provided every reference is updated.
- Whether `ROOT_DIR` is derived from `SCRIPT_DIR` in one line or through a helper, provided the paths above result.
- The order of the `git mv` and file edits, provided the commit is cohesive.
