# llama.cpp Version Conf Script — Design

Date: 2026-12-09

## Intent

Issue #52, part of #31. When an add-support issue for a new llama.cpp release is accepted, #31's flow writes `conf/llamacpp-<version>.env` on the branch it creates. Today that file is typed by hand. `HF_UI_VERSION=b12977` in `conf/llamacpp-v1.1.1.env` was looked up manually from the release commit. The script replaces that lookup. It also makes the flow stop with a message when it cannot find a correct value, instead of writing an empty or wrong UI pin.

## Terms

- **Axis**: one of three groups in the project manifest, `llama-cpp`, `amd-rocm` and `amd-arch`. Each group lists the version files for one component. The groups are defined in `docs/superpowers/specs/2026-11-11-project-release-manifest-design.md`, and `scripts/release_manifest_tool.sh` accepts only these three names.
- **Stem**: a version file's name without its directory and `.env` suffix. The stem `llamacpp-v0.5.0` names `conf/llamacpp-v0.5.0.env`. The manifest lists stems, not paths.
- **Release tag**: a git tag on the llama.cpp repository, `https://github.com/ggml-org/llama.cpp.git`, such as `v1.1.1`. The **release commit** is the commit the tag points to. For `v1.1.1` that is `1579b02545274244eb159d204218d8dfab37baf0`, which this spec abbreviates to `1579b025`. Checked on 2026-12-09 with `git ls-remote --tags`.
- **bNNNN build tag**: a second git tag on the same repository, named `b` followed by an integer build number, such as `b12977`. The tag `b12977` points to the same commit as `v1.1.1`. Checked on 2026-12-09: the repository has about 8,300 `bNNNN` tags. Upstream reads these tags with `git describe --tags --match "b[0-9]*"` in `ui/apps/chat/CMakeLists.txt`.
- **Web UI bundle**: the web chat interface for llama.cpp. Upstream either builds it from its `ui/` source or downloads a prebuilt copy, and compiles the result into the build (`ui/apps/chat/CMakeLists.txt` and `scripts/ui-assets.cmake`, both at tag `v1.1.1`).
- **Hugging Face bucket `ggml-org/llama-ui`**: the Hugging Face storage that holds prebuilt web UI bundles, one per tag. Upstream sets it with `LLAMA_UI_HF_BUCKET` in `ui/apps/chat/CMakeLists.txt`. The bundle is fetched from `https://huggingface.co/buckets/<bucket>/resolve/<tag>/dist.tar.gz`, as `scripts/ui-assets.cmake` builds that URL.
- **`dist.tar.gz` and `dist.tar.gz.sha256`**: `dist.tar.gz` is the web UI bundle archive. `dist.tar.gz.sha256` holds its expected SHA-256 checksum. The build downloads the checksum first and the archive second, and it rejects an archive whose checksum does not match (`scripts/ui-assets.cmake`, the download and checksum steps).
- **`HF_UI_VERSION`**: the build variable that names the bundle tag to download. Upstream sets it from the `HF_UI_VERSION` environment variable, or else from the build number as `b<number>`, or else leaves it empty (`ui/apps/chat/CMakeLists.txt`). In this repository, `src/docker/Dockerfile.rocm` declares it as a build argument (`ARG HF_UI_VERSION`), and `build-rocm.sh` passes the version file's value to it.
- **Why the version file pins it**: a shallow git clone has no history, so the build cannot count commits to derive the build number. Upstream says so in a comment in `ui/apps/chat/CMakeLists.txt`, at lines 29 and 30 of tag `v1.1.1`. The version file therefore sets the `bNNNN` tag explicitly.

## Goals

### The script writes the version file

`scripts/write-llamacpp-version-conf.sh <release-tag> <issue-number>` writes `conf/llamacpp-<release-tag>.env`. The file carries the header comments and per-key comments of the existing version files, the three keys `LLAMA_CPP_VERSION`, `LLAMA_ARG_PORT` and `HF_UI_VERSION`, and two metadata comment lines recording the creation date and the backing issue. `LLAMA_CPP_VERSION` is the input tag. The issue number is the second argument, supplied by #31's flow from the add-support issue.

### The file contains exactly the three version keys

```gherkin
Scenario: The script writes exactly the three version keys
  Given the release tag v1.1.1 resolves to commit 1579b025 which carries tag b12977
  And conf/llamacpp-v0.5.0.env sets LLAMA_ARG_PORT=8080
  When scripts/write-llamacpp-version-conf.sh v1.1.1 52 runs
  Then conf/llamacpp-v1.1.1.env contains exactly the three key lines LLAMA_CPP_VERSION=v1.1.1, LLAMA_ARG_PORT=8080 and HF_UI_VERSION=b12977
```

### The derived tag is the bNNNN tag on the release commit

The script resolves the release tag to a commit with `git ls-remote --tags <repo> refs/tags/<tag>^{}`, then lists the `bNNNN` tags with `git ls-remote --tags <repo>` and keeps those whose SHA matches. No clone is made.

```gherkin
Scenario: A single bNNNN tag on the release commit is derived
  Given the release tag v1.1.1 resolves to commit 1579b025
  And commit 1579b025 is the only commit carrying a bNNNN tag, which is b12977
  When the script derives HF_UI_VERSION
  Then HF_UI_VERSION is b12977
```

### The highest bNNNN wins when a commit carries several

Build numbers are compared as integers, so `b12977` beats `b9999`. This is the decision recorded for the issue's open question.

```gherkin
Scenario: The highest numbered bNNNN tag wins
  Given the release commit carries tags b12977 and b12980
  When the script derives HF_UI_VERSION
  Then HF_UI_VERSION is b12980
```

```gherkin
Scenario: Build numbers compare as integers, not as text
  Given the release commit carries tags b9999 and b12977
  When the script derives HF_UI_VERSION
  Then HF_UI_VERSION is b12977
```

### The port is carried over from the previous version file

The previous version file is the `conf/llamacpp-v*.env` file with the highest version below the release tag, ordered with `sort -V`. Its `LLAMA_ARG_PORT` is copied unchanged.

```gherkin
Scenario: LLAMA_ARG_PORT is copied from the nearest lower version file
  Given conf/llamacpp-v0.5.0.env sets LLAMA_ARG_PORT=8080
  And conf/llamacpp-v1.0.0.env sets LLAMA_ARG_PORT=9000
  When the script writes conf/llamacpp-v1.1.1.env
  Then conf/llamacpp-v1.1.1.env sets LLAMA_ARG_PORT=9000
```

```gherkin
Scenario: A release with no lower version file stops before writing
  Given conf/ contains no llamacpp-v*.env file
  When the script runs for v1.1.1
  Then it exits non-zero
  And stderr names the missing previous version file
  And conf/llamacpp-v1.1.1.env is not created
```

### The file carries the header comments of the version files

The header comment block and the per-key comments are the template the existing version files use, with the release tag, the commit and the `bNNNN` tag filled in.

```gherkin
Scenario: The written file carries the header comments of the version files
  Given conf/llamacpp-v0.5.0.env has a header comment block that names tag v0.5.0
  When the script runs for v1.1.1 in a fixture copy of the tree
  Then the comment lines before LLAMA_CPP_VERSION in conf/llamacpp-v1.1.1.env equal those of conf/llamacpp-v0.5.0.env with v0.5.0 replaced by v1.1.1
```

### The file records its creation date

```gherkin
Scenario: The written file records the UTC date of the run
  Given the system clock reads the UTC date D
  When scripts/write-llamacpp-version-conf.sh v1.1.1 52 runs
  Then conf/llamacpp-v1.1.1.env contains the line # Created: D
```

### The file records the backing issue

```gherkin
Scenario: The written file records the backing issue
  Given the script is run with issue number 52
  When scripts/write-llamacpp-version-conf.sh v1.1.1 52 runs
  Then conf/llamacpp-v1.1.1.env contains the line # Backing issue: #52
```

## Goals for failure handling

### A release tag that does not exist stops the script

```gherkin
Scenario: An unknown release tag stops the script
  Given git ls-remote lists no tag equal to the release tag argument
  When the script runs for that release tag
  Then it exits non-zero
  And stderr names the release tag
  And no conf/llamacpp-<release-tag>.env file is created
```

### A missing issue number stops the script

```gherkin
Scenario: A run without an issue number stops the script
  Given the script is run with a release tag and no issue number
  When the script runs for v1.1.1
  Then it exits non-zero
  And stderr names the missing issue number
  And conf/llamacpp-v1.1.1.env is not created
```

### A failed network lookup stops the script

```gherkin
Scenario: A failed git ls-remote stops the script without writing
  Given git ls-remote cannot reach the repository
  When the script runs for v1.1.1
  Then it exits non-zero
  And stderr reports the lookup failure
  And conf/llamacpp-v1.1.1.env is not created
```

### A commit with no bNNNN tag stops the script

The issue requires this to stop rather than write an empty value.

```gherkin
Scenario: A release commit without a bNNNN tag stops the script
  Given the release tag v1.1.1 resolves to a commit with no bNNNN tag
  When the script runs for v1.1.1
  Then it exits non-zero
  And stderr names the release tag v1.1.1
  And conf/llamacpp-v1.1.1.env is not created
```

### An unresolved Hugging Face bundle stops the script

```gherkin
Scenario: A bundle that does not return HTTP 302 stops the script
  Given HF_UI_VERSION derives to b12977
  And the dist.tar.gz.sha256 URL for b12977 returns HTTP 404
  When the script runs for v1.1.1
  Then it exits non-zero
  And stderr names the tag b12977
  And conf/llamacpp-v1.1.1.env is not created
```

```gherkin
Scenario: A bundle that returns HTTP 302 passes the check
  Given HF_UI_VERSION derives to b12977
  And the dist.tar.gz.sha256 URL for b12977 returns HTTP 302
  When the script runs for v1.1.1
  Then it exits zero
  And conf/llamacpp-v1.1.1.env is written
```

## Goals for an existing version file

### An existing version file is completed, not replaced

If the output file already exists, the script performs every derivation and check first. It then compares the file with the expected lines. Missing lines are appended after the existing lines, in template order. An existing line is never rewritten.

### A complete existing version file is left unchanged

```gherkin
Scenario: A complete existing version file is left unchanged
  Given conf/llamacpp-v1.1.1.env already holds every expected line
  When the script runs for v1.1.1 with issue number 52
  Then it exits zero
  And conf/llamacpp-v1.1.1.env is unchanged
```

### A missing key line is appended

```gherkin
Scenario: A missing key line is appended after the existing lines
  Given conf/llamacpp-v1.1.1.env holds every expected line except HF_UI_VERSION
  When the script runs for v1.1.1 with issue number 52
  Then it exits zero
  And conf/llamacpp-v1.1.1.env contains the line HF_UI_VERSION=b12977 after its existing lines
```

### A missing metadata line is appended

```gherkin
Scenario: A missing backing issue line is appended after the existing lines
  Given conf/llamacpp-v1.1.1.env holds every expected line except # Backing issue: #52
  When the script runs for v1.1.1 with issue number 52
  Then it exits zero
  And conf/llamacpp-v1.1.1.env contains the line # Backing issue: #52 after its existing lines
```

### A missing header comment line is appended

```gherkin
Scenario: A missing header comment line is appended after the existing lines
  Given conf/llamacpp-v1.1.1.env holds every expected line except the header line # llama.cpp version axis: tag v1.1.1.
  When the script runs for v1.1.1 with issue number 52
  Then it exits zero
  And conf/llamacpp-v1.1.1.env contains the header line # llama.cpp version axis: tag v1.1.1. after its existing lines
```

### An existing metadata line is kept

```gherkin
Scenario: An existing creation date line is kept and not updated
  Given conf/llamacpp-v1.1.1.env contains the line # Created: 2026-11-01
  When the script runs for v1.1.1 with issue number 52 on a UTC date D that differs from 2026-11-01
  Then conf/llamacpp-v1.1.1.env still contains the line # Created: 2026-11-01
  And conf/llamacpp-v1.1.1.env does not contain the line # Created: D
```

### A conflicting key value stops the script

```gherkin
Scenario: An existing key line with a different value stops the script
  Given conf/llamacpp-v1.1.1.env contains HF_UI_VERSION=b12000
  And the release commit derives HF_UI_VERSION=b12977
  When the script runs for v1.1.1 with issue number 52
  Then it exits non-zero
  And stderr names HF_UI_VERSION and both values
  And conf/llamacpp-v1.1.1.env is unchanged
```

### A failed check leaves an existing version file unchanged

```gherkin
Scenario: A failed bundle check leaves an incomplete existing version file unchanged
  Given conf/llamacpp-v1.1.1.env holds every expected line except HF_UI_VERSION
  And the dist.tar.gz.sha256 URL for b12977 returns HTTP 404
  When the script runs for v1.1.1 with issue number 52
  Then it exits non-zero
  And conf/llamacpp-v1.1.1.env is unchanged
```

## Goals for the written file

### The written HF_UI_VERSION matches the bNNNN format

`tests/test_build_args.sh` already requires `^HF_UI_VERSION=b[0-9]+$` in every version file. The script's output must pass that format.

```gherkin
Scenario: The written file passes the bNNNN format check
  Given the script has written conf/llamacpp-v1.1.1.env
  When the HF_UI_VERSION line is matched against ^HF_UI_VERSION=b[0-9]+$
  Then the line matches
```

### Hand-written v1.1.1 is reproduced

`conf/llamacpp-v1.1.1.env` was written by hand and is untracked. Its values and comments are the expected output for v1.1.1 and serve as a check on the script.

```gherkin
Scenario: The script reproduces the hand-checked v1.1.1 values and comments
  Given the fixture repository resolves v1.1.1 to commit 1579b025 carrying b12977
  And the previous version file is conf/llamacpp-v0.5.0.env
  When the script runs for v1.1.1 with issue number 52 in a copy of the tree
  Then the three key lines equal those in conf/llamacpp-v1.1.1.env
  And the comment lines equal those in conf/llamacpp-v1.1.1.env, except the two metadata lines
```

## Goals for the manifest and commits

### The script adds the version to the llama.cpp support list

The script adds the new stem with `scripts/release_manifest_tool.sh --add llama-cpp <stem>`, which appends it to the end of the list.

```gherkin
Scenario: The script adds the new stem to the llama-cpp list
  Given build-conf/project-release.yaml lists only llamacpp-v0.5.0 under llama-cpp
  When scripts/write-llamacpp-version-conf.sh v1.1.1 52 completes
  Then the llama-cpp list is llamacpp-v0.5.0 followed by llamacpp-v1.1.1
```

### The version file is committed on its own

The script commits `conf/llamacpp-<tag>.env` before it changes the manifest.

```gherkin
Scenario: The version file commit changes only the version file
  Given the script has written conf/llamacpp-v1.1.1.env
  When the script commits the version file
  Then the new commit changes only conf/llamacpp-v1.1.1.env
```

```gherkin
Scenario: The version file commit subject names the version file
  Given the script has written conf/llamacpp-v1.1.1.env
  When the script commits the version file
  Then the commit subject is Add llamacpp-v1.1.1 version file
```

```gherkin
Scenario: The version file commit body names the backing issue
  Given the script has written conf/llamacpp-v1.1.1.env for issue 52
  When the script commits the version file
  Then the commit body contains Refs #52
```

### The manifest change is committed on its own

The script commits `build-conf/project-release.yaml` as a second commit, after the version file commit.

```gherkin
Scenario: The manifest commit changes only the manifest
  Given the script has added llamacpp-v1.1.1 to the llama-cpp list
  When the script commits the manifest
  Then the new commit changes only build-conf/project-release.yaml
```

```gherkin
Scenario: The manifest commit subject names the added version
  Given the script has added llamacpp-v1.1.1 to the llama-cpp list
  When the script commits the manifest
  Then the commit subject is Add llamacpp-v1.1.1 to the llama.cpp support list
```

### A complete run with nothing to change commits nothing

```gherkin
Scenario: A run that changes nothing makes no commit
  Given conf/llamacpp-v1.1.1.env already holds every expected line
  And build-conf/project-release.yaml already lists llamacpp-v1.1.1 under llama-cpp
  When the script runs for v1.1.1 with issue number 52
  Then it exits zero
  And no new commit is made
```

### A complete version file with a missing manifest entry commits only the manifest

```gherkin
Scenario: A complete version file with a missing manifest entry commits only the manifest
  Given conf/llamacpp-v1.1.1.env already holds every expected line
  And build-conf/project-release.yaml does not list llamacpp-v1.1.1 under llama-cpp
  When the script runs for v1.1.1 with issue number 52
  Then it exits zero
  And the only new commit changes only build-conf/project-release.yaml
```

### A failed check makes no commit

```gherkin
Scenario: A failed bundle check makes no commit
  Given the dist.tar.gz.sha256 URL for b12977 returns HTTP 404
  When the script runs for v1.1.1 with issue number 52
  Then it exits non-zero
  And no new commit is made
```

## Flow

```mermaid
graph TB
    A[Release tag and issue number] --> B[ls-remote: tag to commit SHA]
    B -->|tag missing| X1[Stop: report tag]
    B --> C[ls-remote: list bNNNN tags]
    C --> D[Keep tags on the same SHA]
    D -->|none| X2[Stop: no bNNNN tag]
    D --> E[Choose highest numeric bNNNN]
    E --> F[Check HF bundle returns 302]
    F -->|not 302| X3[Stop: bundle unresolved]
    F --> G[Carry LLAMA_ARG_PORT from nearest lower file]
    G --> H[Write conf/llamacpp-tag.env with header, keys and metadata]
    H --> I[Commit conf/llamacpp-tag.env]
    I --> J[Add stem to llama-cpp list with release_manifest_tool.sh]
    J --> K[Commit build-conf/project-release.yaml]
```

## Approaches

1. **Bash script in `scripts/` (chosen).** The repo's build and release tooling is bash (`scripts/build-rocm.sh`, `scripts/release_manifest_tool.sh`), and the tests in `tests/` are bash. The script needs only `git`, `curl` and `sort`.
2. **Python script.** Would parse tags more safely, but no Python tooling exists in `scripts/`, and it would add a runtime dependency to the flow for little gain.

The highest-number rule for multiple `bNNNN` tags was chosen by the user.

## Constraints

- No clone. Lookups use `git ls-remote` only.
- The upstream repository is `https://github.com/ggml-org/llama.cpp.git`. The script reads it from one variable, so tests can point it at a fixture.
- Upstream v1 tags were checked on 2026-12-09 with `git ls-remote --tags`: `v1.0.0`, `v1.1.0` and `v1.1.1` exist, and no `v1.2.0` or `v1.3.0` tag exists. The examples use only `v1.1.1` for the new release and existing tags for the previous ones.
- The HF bundle check needs network access and is a live check. Tests stub `curl`.
- The bundle probe URL is `https://huggingface.co/buckets/ggml-org/llama-ui/resolve/<tag>/dist.tar.gz.sha256`. It was confirmed on 2026-12-09: a request for `b12977` returns HTTP 302 without following redirects. The same tag's `dist.tar.gz` also returns 302, and `build-rocm.sh` logs that bundle as the one it downloads.
- The script commits its results itself, as two commits (see the commit goals below). Each commit names only the files it changed.

## Non-goals

- Deriving `LLAMA_CPP_VERSION` or `LLAMA_ARG_PORT` from upstream. The port is carried over, not discovered (issue #52 scope).
- Changing `Dockerfile.rocm`, `build-rocm.sh`, or the workflow. Wiring the script into #31's flow belongs to #31.

## Decisions

- **User decision:** the script commits its version file when it completes, and adds the version to `build-conf/project-release.yaml` with `scripts/release_manifest_tool.sh --add`, then commits that change.
- **My call:** the two commits are separate. The version file commit comes first, so the manifest never names a file that is not in git.
- **My call:** the commit subjects are `Add llamacpp-<tag> version file` and `Add llamacpp-<tag> to the llama.cpp support list`. The version file commit body is `Refs #<issue>`.
- **My call:** if the manifest already lists the stem, the script does not call `--add`, because the tool rejects a duplicate.
- **My call:** a run that changes nothing makes no commit.
- **My call:** the issue number is a second positional argument, supplied by #31's flow.
- **My call:** the creation date is read from the clock when the script runs (`date -u +%F`), written as `YYYY-MM-DD` in a line `# Created: <date>`. Tests set the date by stubbing `date`, so no scenario hard-codes it.
- **My call:** the backing issue is written as a line `# Backing issue: #<number>`.
- **My call:** the header and per-key comments come from a template in the script, with the tag, commit and `bNNNN` tag filled in.
- **My call:** when the version file exists, the script appends each missing line after the existing lines, in template order, and never rewrites an existing line.
- **My call:** an existing key line with a different value stops the script. The file is left unchanged, because the values disagree and only a person can say which is right.
- **My call:** an existing metadata line is kept, even when its value differs from this run's date or issue number.
- **My call:** every derivation and check runs before an existing file is changed. On any failure the file is left as it was: a new file is not created, and an existing file is not changed.
- **My call:** the bundle probe is a request that does not follow redirects (no `curl -L`) and expects HTTP 302. Following the redirect would test the CDN rather than the tag.
- **User decision:** multiple `bNNNN` tags on one commit resolve to the highest number.

## What's left to the builder

- Exact test assertions, their wording, and the fixture layout.
- How `git ls-remote` and `curl` are stubbed in tests.
- The exit codes and message wording.
