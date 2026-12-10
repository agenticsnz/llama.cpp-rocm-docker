# llama.cpp Version Addition Scripts: Design

Date: 2026-12-09

## Intent

Adding a llama.cpp release to the project is manual today: create a branch for the add-support issue, look up the web UI build tag on the release commit, type `conf/llamacpp-<version>.env`, add the version to `build-conf/project-release.yaml`, commit, and open a pull request. This design replaces those steps with three bash scripts.

It covers the llama.cpp side of #31, and is the design for issue #52. #31 will later add a central orchestrator script that calls these scripts, with a workflow `.yml` that does as little as possible around it. The workflows ship with release 1.2.0. Until then the scripts are run and tested locally.

## Goals

- One command each to create the issue branch, add the llama.cpp version and open the pull request.
- The branch and pull request scripts work for any issue, so other flows can use them.
- A value that cannot be determined or verified stops the run. Nothing is guessed.
- An orchestrator can call every script without a prompt.

## Non-goals

- The orchestrator script and the workflow `.yml`. They belong to #31.
- The compatibility matrix. It belongs to #28.
- The ROCm version file (#51).
- Deciding how axis additions are released. The project version describes the non-axis parts of the image, so tying axes to releases is to be reconsidered after 1.2.0.
- A second label per add-support form, so that workflows can tell the forms apart. It belongs to #31.
- Closing the add-support issue. GitHub's closing keywords do nothing on a pull request into a non-default branch ([Linking a pull request to an issue](https://docs.github.com/en/issues/tracking-your-work-with-issues/using-issues/linking-a-pull-request-to-an-issue#linking-a-pull-request-to-an-issue-using-a-keyword)).

## Anti-goals

These would make the work a failure even if it ran:

- A version file with an empty or wrong `HF_UI_VERSION`.
- A version file committed without its manifest entry, or the reverse.
- Issue text being executed or reaching a file path unchecked.
- A branch or pull request script that only works for llama.cpp.

## Approaches

| Approach | Trade-off |
|---|---|
| **A. Three standalone scripts (chosen)** | Each runs and tests on its own, and two are reusable. The caller must know the order. |
| B. The three plus a wrapper | One command locally, but the wrapper duplicates the sequencing #31's orchestrator will hold. |
| C. One script with subcommands | One entry point, but the generic steps end up inside a llama.cpp tool. |

A was chosen because it keeps the generic steps reusable and leaves sequencing to #31.

## Constraints

- Bash, matching the existing tooling. The three scripts exist only for CI/CD, so they live in `.cicd/scripts/`. Their tests live in `tests/`.
- The manifest is changed only through `scripts/release_manifest_tool.sh --add`, which needs `yq` v4.
- llama.cpp is never cloned. Upstream is queried with `git ls-remote`.
- The scripts act on the repository that contains them. A branch created from a base that does not yet carry the scripts will not have them, so running all three by hand works once they are on the base branch.
- Automated tests stub `gh`, `curl` and the upstream `git ls-remote` queries. Running the pull request script by hand opens a real pull request.
- In a workflow, `gh` reads its credential from `GH_TOKEN` ([Using GitHub CLI in workflows](https://docs.github.com/en/actions/how-tos/write-workflows/choose-what-workflows-do/use-github-cli)). Supplying it is the caller's job.

## Behaviour common to all three scripts

```
.cicd/scripts/create-issue-branch.sh   <issue-number> <base-branch>
.cicd/scripts/add-llamacpp-version.sh  <release-tag> <issue-number>
.cicd/scripts/open-issue-pr.sh         <issue-number> <base-branch>
```

The base branch is always passed in, never worked out, so the link between axes and releases can change without changing the scripts.

A script succeeds with exit status 0. It fails with a message on stderr: status 2 for wrong arguments and status 1 for a failed check or step, as `release_manifest_tool.sh` does (my call). On success the last line of stdout is the one result a caller needs: the branch name, the version file path or the pull request URL (my call).

Every argument is required, and an issue number must be digits only.

A missing argument stops each script before it does anything.

**create-issue-branch.sh without a base branch is a usage error**

```gherkin
Scenario: create-issue-branch.sh without a base branch is a usage error
  Given a repository on branch main
  When create-issue-branch.sh 123 runs
  Then it exits 2 with usage on stderr
```

**create-issue-branch.sh without any argument is a usage error**

```gherkin
Scenario: create-issue-branch.sh without any argument is a usage error
  Given a repository on branch main
  When create-issue-branch.sh runs with no arguments
  Then it exits 2 with usage on stderr
```

**add-llamacpp-version.sh without an issue number is a usage error**

```gherkin
Scenario: add-llamacpp-version.sh without an issue number is a usage error
  Given a repository with a clean manifest
  When add-llamacpp-version.sh v0.6.0 runs
  Then it exits 2 with usage on stderr
```

**add-llamacpp-version.sh without any argument is a usage error**

```gherkin
Scenario: add-llamacpp-version.sh without any argument is a usage error
  Given a repository with a clean manifest
  When add-llamacpp-version.sh runs with no arguments
  Then it exits 2 with usage on stderr
```

**open-issue-pr.sh without a base branch is a usage error**

```gherkin
Scenario: open-issue-pr.sh without a base branch is a usage error
  Given a repository on an issue branch
  When open-issue-pr.sh 123 runs
  Then it exits 2 with usage on stderr
```

**open-issue-pr.sh without any argument is a usage error**

```gherkin
Scenario: open-issue-pr.sh without any argument is a usage error
  Given a repository on an issue branch
  When open-issue-pr.sh runs with no arguments
  Then it exits 2 with usage on stderr
```

**A non-numeric issue number is a usage error**

```gherkin
Scenario: A non-numeric issue number is a usage error
  Given a repository on branch main
  When create-issue-branch.sh "12;ls" releases/release-1.2.0 runs
  Then it exits 2 with usage on stderr
```

**add-llamacpp-version.sh rejects a non-numeric issue number**

```gherkin
Scenario: add-llamacpp-version.sh rejects a non-numeric issue number
  Given a repository with a clean manifest
  When add-llamacpp-version.sh v0.6.0 abc runs
  Then it exits 2 with usage on stderr
```

**open-issue-pr.sh rejects a non-numeric issue number**

```gherkin
Scenario: open-issue-pr.sh rejects a non-numeric issue number
  Given a repository on an issue branch
  When open-issue-pr.sh abc releases/release-1.2.0 runs
  Then it exits 2 with usage on stderr
```

An extra argument is also a usage error (my call), and a usage error is reported before the script touches anything.

**An extra argument is a usage error**

```gherkin
Scenario: An extra argument is a usage error
  Given a repository on branch main
  When create-issue-branch.sh 123 releases/release-1.2.0 extra runs
  Then it exits 2 with usage on stderr
```

**A usage error calls nothing**

```gherkin
Scenario: A usage error calls nothing
  Given stubbed gh and git ls-remote that record their calls
  When add-llamacpp-version.sh v0.6.0 runs
  Then neither stub records a call
```

No script prompts, so an orchestrator can run it unattended.

**A script completes with no terminal input**

```gherkin
Scenario: A script completes with no terminal input
  Given standard input is closed
  When open-issue-pr.sh 123 releases/release-1.2.0 runs on a ready issue branch
  Then it exits 0
```

A git command that fails is a failed step like any other: the script exits 1 with a message and never carries git's own status out. Each script also works when called by a relative path with `CDPATH` set.

**A failed branch switch exits 1**

```gherkin
Scenario: A failed branch switch exits 1
  Given git switch fails
  When create-issue-branch.sh 123 releases/release-1.2.0 runs
  Then it exits 1
```

**A failed commit count exits 1**

```gherkin
Scenario: A failed commit count exits 1
  Given git rev-list fails
  When open-issue-pr.sh 123 releases/release-1.2.0 runs
  Then it exits 1 and nothing is pushed
```

**A failed manifest status check stops the version script**

```gherkin
Scenario: A failed manifest status check stops the version script
  Given git status fails
  When add-llamacpp-version.sh v0.6.0 123 runs
  Then it exits 1 and no file is written
```

**create-issue-branch.sh runs with CDPATH set**

```gherkin
Scenario: create-issue-branch.sh runs with CDPATH set
  Given CDPATH is exported
  When create-issue-branch.sh 123 releases/release-1.2.0 runs by a relative path
  Then it exits 0
```

**add-llamacpp-version.sh runs with CDPATH set**

```gherkin
Scenario: add-llamacpp-version.sh runs with CDPATH set
  Given CDPATH is exported
  When add-llamacpp-version.sh v0.6.0 123 runs by a relative path
  Then it exits 0
```

**open-issue-pr.sh runs with CDPATH set**

```gherkin
Scenario: open-issue-pr.sh runs with CDPATH set
  Given CDPATH is exported
  When open-issue-pr.sh 123 releases/release-1.2.0 runs by a relative path
  Then it exits 0
```

A base branch that cannot be fetched is reported as exactly that, since the cause may be the network or credentials as easily as a missing branch.

**The branch script reports a failed fetch**

```gherkin
Scenario: The branch script reports a failed fetch
  Given origin cannot be reached
  When create-issue-branch.sh 123 releases/release-1.2.0 runs
  Then stderr says the base branch could not be fetched from origin
```

**The pull request script reports a failed fetch**

```gherkin
Scenario: The pull request script reports a failed fetch
  Given origin cannot be reached
  When open-issue-pr.sh 123 releases/release-1.2.0 runs
  Then stderr says the base branch could not be fetched from origin
```

An issue number must name an issue. GitHub numbers issues and pull requests from one sequence and `gh issue view` answers for either, so each script checks the number's URL and rejects a pull request before it changes anything. This means `add-llamacpp-version.sh` also needs `gh`.

**The branch script rejects a pull request number**

```gherkin
Scenario: The branch script rejects a pull request number
  Given number 46 is a pull request with the label bug
  When create-issue-branch.sh 46 releases/release-1.2.0 runs
  Then it exits 1 and no branch is created
```

**The version script rejects a pull request number**

```gherkin
Scenario: The version script rejects a pull request number
  Given number 46 is a pull request
  When add-llamacpp-version.sh v0.6.0 46 runs
  Then it exits 1 and no file is written
```

**The pull request script rejects a pull request number**

```gherkin
Scenario: The pull request script rejects a pull request number
  Given number 46 is a pull request
  When open-issue-pr.sh 46 releases/release-1.2.0 runs
  Then it exits 1 and nothing is pushed
```

**The version script stops when the number cannot be read**

```gherkin
Scenario: The version script stops when the number cannot be read
  Given gh issue view fails for number 999
  When add-llamacpp-version.sh v0.6.0 999 runs
  Then it exits 1 and no file is written
```

## create-issue-branch.sh

The script creates the branch that `CONTRIBUTING.md` requires, `<label>/issue-<number>-<short-description>`, from the base branch as it is on `origin`, and switches to it so the next script commits there. It does not commit or push.

The label is the issue's one label out of `bug`, `enhancement`, `infrastructure` and `add-targets`. Other labels are ignored.

The short description comes from the issue title (my call). Each whitespace-separated word is lowercased, every run of other characters inside it becomes a hyphen, and hyphens at its ends are removed. Words left empty are dropped and the first five are kept. A form prefix such as `[Add llama.cpp]:` counts as words. Because only `a-z`, `0-9` and hyphens survive, a title cannot inject anything into the branch name.

**An add-support issue gets its branch**

```gherkin
Scenario: An add-support issue gets its branch
  Given issue 123 has the label add-targets and the title "[Add llama.cpp]: v0.6.0"
  And origin has the branch releases/release-1.2.0
  When create-issue-branch.sh 123 releases/release-1.2.0 runs
  Then the current branch is add-targets/issue-123-add-llama-cpp-v0-6-0
```

**The new branch starts at the base branch on origin**

```gherkin
Scenario: The new branch starts at the base branch on origin
  Given the local releases/release-1.2.0 is one commit behind origin
  When create-issue-branch.sh 123 releases/release-1.2.0 runs
  Then the new branch points at the commit origin has for releases/release-1.2.0
```

**The branch script does not commit**

```gherkin
Scenario: The branch script does not commit
  Given origin's releases/release-1.2.0 is at commit C
  When create-issue-branch.sh 123 releases/release-1.2.0 succeeds
  Then the new branch points at C
```

**The branch script does not push**

```gherkin
Scenario: The branch script does not push
  Given a valid add-support issue 123
  When create-issue-branch.sh 123 releases/release-1.2.0 succeeds
  Then origin has no new branch
```

**The branch name is the last line of stdout**

```gherkin
Scenario: The branch name is the last line of stdout
  Given issue 123 has the label add-targets and the title "[Add llama.cpp]: v0.6.0"
  When create-issue-branch.sh 123 releases/release-1.2.0 succeeds
  Then the last line of stdout is add-targets/issue-123-add-llama-cpp-v0-6-0
```

**A long title is cut to five words**

```gherkin
Scenario: A long title is cut to five words
  Given issue 124 has the label bug and the title "Container toolkit is not detected on rootless hosts"
  When create-issue-branch.sh 124 releases/release-1.2.0 runs
  Then the current branch is bug/issue-124-container-toolkit-is-not-detected
```

**Shell characters in a title do not reach the branch name**

```gherkin
Scenario: Shell characters in a title do not reach the branch name
  Given issue 125 has the label bug and the title "Crash on $(reboot) start"
  When create-issue-branch.sh 125 releases/release-1.2.0 runs
  Then the current branch is bug/issue-125-crash-on-reboot-start
```

**A label outside the four is ignored**

```gherkin
Scenario: A label outside the four is ignored
  Given issue 123 has the labels add-targets and llama-cpp
  When create-issue-branch.sh 123 releases/release-1.2.0 runs
  Then the branch name starts with add-targets/
```

**A bug issue gets a bug branch**

```gherkin
Scenario: A bug issue gets a bug branch
  Given issue 123 has the label bug
  When create-issue-branch.sh 123 releases/release-1.2.0 runs
  Then the branch name starts with bug/
```

**An enhancement issue gets an enhancement branch**

```gherkin
Scenario: An enhancement issue gets an enhancement branch
  Given issue 123 has the label enhancement
  When create-issue-branch.sh 123 releases/release-1.2.0 runs
  Then the branch name starts with enhancement/
```

**An infrastructure issue gets an infrastructure branch**

```gherkin
Scenario: An infrastructure issue gets an infrastructure branch
  Given issue 123 has the label infrastructure
  When create-issue-branch.sh 123 releases/release-1.2.0 runs
  Then the branch name starts with infrastructure/
```

**A word with no usable characters is dropped**

```gherkin
Scenario: A word with no usable characters is dropped
  Given issue 126 has the label bug and the title "Build fails - on arm"
  When create-issue-branch.sh 126 releases/release-1.2.0 runs
  Then the current branch is bug/issue-126-build-fails-on-arm
```

The script stops, creating no branch, when it cannot form a valid name or start point: the issue cannot be read, it has none or more than one of the four labels, the title gives fewer than three words, the base branch is not on `origin`, or the branch already exists.

**An issue that cannot be read stops the script**

```gherkin
Scenario: An issue that cannot be read stops the script
  Given gh issue view fails for issue 999
  When create-issue-branch.sh 999 releases/release-1.2.0 runs
  Then it exits 1 and no branch is created
```

**An issue with none of the four labels stops the script**

```gherkin
Scenario: An issue with none of the four labels stops the script
  Given issue 123 has no labels
  When create-issue-branch.sh 123 releases/release-1.2.0 runs
  Then it exits 1 and no branch is created
```

**An issue with two of the four labels stops the script**

```gherkin
Scenario: An issue with two of the four labels stops the script
  Given issue 123 has the labels bug and add-targets
  When create-issue-branch.sh 123 releases/release-1.2.0 runs
  Then it exits 1 and no branch is created
```

**A title with fewer than three words stops the script**

```gherkin
Scenario: A title with fewer than three words stops the script
  Given issue 123 has the label bug and the title "It crashes"
  When create-issue-branch.sh 123 releases/release-1.2.0 runs
  Then it exits 1 and no branch is created
```

**A base branch missing from origin stops the script**

```gherkin
Scenario: A base branch missing from origin stops the script
  Given origin has no branch releases/release-9.9.9
  When create-issue-branch.sh 123 releases/release-9.9.9 runs
  Then it exits 1 and no branch is created
```

**A branch that exists locally stops the script**

```gherkin
Scenario: A branch that exists locally stops the script
  Given a local branch add-targets/issue-123-add-llama-cpp-v0-6-0 exists
  When create-issue-branch.sh 123 releases/release-1.2.0 runs for that issue
  Then it exits 1 and the current branch is unchanged
```

**A branch that exists on origin stops the script**

```gherkin
Scenario: A branch that exists on origin stops the script
  Given origin has the branch add-targets/issue-123-add-llama-cpp-v0-6-0
  When create-issue-branch.sh 123 releases/release-1.2.0 runs for that issue
  Then it exits 1 and the current branch is unchanged
```

## add-llamacpp-version.sh

The script takes a llama.cpp release tag and the add-support issue number, and adds that release to the current branch: it writes the version file, adds it to the support list and commits both.

### Finding the web UI build tag

The web interface is downloaded at build time as a prebuilt bundle named by a `bNNNN` build tag, held in `HF_UI_VERSION`. The build cannot work the number out from the shallow clone it uses, so the version file has to pin it.

The release tag must have the form `vX.Y.Z` (my call, since the tag comes from a form and ends up in a file path). The script resolves it to a commit with `git ls-remote`, never cloning llama.cpp, and takes the `bNNNN` tag on that same commit. When there are several, the highest number wins. Numbers are compared as integers.

**The bNNNN tag on the release commit is pinned**

```gherkin
Scenario: The bNNNN tag on the release commit is pinned
  Given upstream v0.6.0 resolves to commit d8123504, which carries only b11429
  When add-llamacpp-version.sh v0.6.0 123 runs
  Then the version file contains HF_UI_VERSION=b11429
```

**A tag without a peeled ref is still resolved**

```gherkin
Scenario: A tag without a peeled ref is still resolved
  Given upstream lists v0.6.0 with no ^{} line, pointing at a commit that carries b11429
  When add-llamacpp-version.sh v0.6.0 123 runs
  Then the version file contains HF_UI_VERSION=b11429
```

**The highest of several build tags wins**

```gherkin
Scenario: The highest of several build tags wins
  Given the release commit carries b9999 and b11429
  When add-llamacpp-version.sh v0.6.0 123 runs
  Then the version file contains HF_UI_VERSION=b11429
```

**llama.cpp is not cloned**

```gherkin
Scenario: llama.cpp is not cloned
  Given a stubbed git that records its llama.cpp commands
  When add-llamacpp-version.sh v0.6.0 123 succeeds
  Then the only upstream command recorded is ls-remote
```

If the bundle for a pinned tag cannot be downloaded, the llama.cpp build falls back to the `latest` bundle without failing ([`ui-assets.cmake`, `hf_download`, at v0.6.0](https://github.com/ggml-org/llama.cpp/blob/v0.6.0/scripts/ui-assets.cmake)). A bad pin would therefore go unnoticed, so the script checks that `https://huggingface.co/buckets/ggml-org/llama-ui/resolve/<bNNNN>/dist.tar.gz.sha256` answers HTTP 302 without following the redirect, as #52 asks.

**A bundle that answers 302 passes the check**

```gherkin
Scenario: A bundle that answers 302 passes the check
  Given the bundle URL for b11429 answers 302
  When add-llamacpp-version.sh v0.6.0 123 runs
  Then it exits 0
```

**The redirect is not followed**

```gherkin
Scenario: The redirect is not followed
  Given the bundle URL for b11429 answers 302 to a URL that answers 404
  When add-llamacpp-version.sh v0.6.0 123 runs
  Then it exits 0
```

**A bundle that does not answer 302 stops the script**

```gherkin
Scenario: A bundle that does not answer 302 stops the script
  Given the bundle URL for b11429 answers 404
  When add-llamacpp-version.sh v0.6.0 123 runs
  Then it exits 1 with b11429 named on stderr
```

**A bundle request with no response stops the script**

```gherkin
Scenario: A bundle request with no response stops the script
  Given the request for the bundle URL times out
  When add-llamacpp-version.sh v0.6.0 123 runs
  Then it exits 1 and no file is written
```

**A malformed release tag stops the script**

```gherkin
Scenario: A malformed release tag stops the script
  Given the release tag argument is "../v0.6.0"
  When add-llamacpp-version.sh "../v0.6.0" 123 runs
  Then it exits 2 and no file is written
```

**A release tag unknown upstream stops the script**

```gherkin
Scenario: A release tag unknown upstream stops the script
  Given upstream has no tag v9.9.9
  When add-llamacpp-version.sh v9.9.9 123 runs
  Then it exits 1 with v9.9.9 named on stderr
```

**A failed upstream query stops the script**

```gherkin
Scenario: A failed upstream query stops the script
  Given git ls-remote cannot reach upstream
  When add-llamacpp-version.sh v0.6.0 123 runs
  Then it exits 1 and no file is written
```

**A release commit with no build tag stops the script**

```gherkin
Scenario: A release commit with no build tag stops the script
  Given the release commit carries no bNNNN tag
  When add-llamacpp-version.sh v0.6.0 123 runs
  Then it exits 1 and no file is written
```

### Writing the version file

The file is `conf/llamacpp-<release-tag>.env`. For v0.6.0, issue 123, run on 2026-12-09, it reads exactly as follows. The comments follow the existing version files, and `Created` and `Backing issue` are the two metadata lines (their position is my call). `Created` is the UTC date of the run.

```bash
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

`LLAMA_ARG_PORT` is not discoverable upstream. It is copied from the version file with the highest version below the new one, so adding an older release does not pick up a newer release's port.

**The port comes from the nearest lower version**

```gherkin
Scenario: The port comes from the nearest lower version
  Given version files v0.5.0 with port 8080 and v1.1.1 with port 9000
  When add-llamacpp-version.sh v0.6.0 123 runs
  Then conf/llamacpp-v0.6.0.env sets LLAMA_ARG_PORT=8080
```

**Versions compare as numbers**

```gherkin
Scenario: Versions compare as numbers
  Given version files v0.9.0 with port 9000 and v0.10.0 with port 8080
  When add-llamacpp-version.sh v0.11.0 123 runs
  Then conf/llamacpp-v0.11.0.env sets LLAMA_ARG_PORT=8080
```

**No lower version file stops the script**

```gherkin
Scenario: No lower version file stops the script
  Given conf/ holds no llamacpp file with a version below v0.6.0
  When add-llamacpp-version.sh v0.6.0 123 runs
  Then it exits 1 and no file is written
```

**A lower version file without a port stops the script**

```gherkin
Scenario: A lower version file without a port stops the script
  Given the nearest lower version file has no LLAMA_ARG_PORT line
  When add-llamacpp-version.sh v0.6.0 123 runs
  Then it exits 1 and no file is written
```

### Adding to the support list and committing

The script adds `llamacpp-<release-tag>` to the `llama-cpp` list with `release_manifest_tool.sh --add`, then makes **one commit containing both the version file and the manifest**. The commit is the atomic unit: either both are committed or the working tree is as it was before the run. The subject is `Add llama.cpp <release-tag> support` and the body is `Refs #<issue>` (my call).

**The new version is listed in the manifest**

```gherkin
Scenario: The new version is listed in the manifest
  Given the llama-cpp list holds only llamacpp-v0.5.0
  When add-llamacpp-version.sh v0.6.0 123 succeeds
  Then the llama-cpp list holds llamacpp-v0.5.0 then llamacpp-v0.6.0
```

**Both files are in one commit**

```gherkin
Scenario: Both files are in one commit
  Given the current branch has HEAD at commit C
  When add-llamacpp-version.sh v0.6.0 123 succeeds
  Then there is exactly one commit after C, changing the version file and the manifest
```

**The commit subject names the version**

```gherkin
Scenario: The commit subject names the version
  Given a repository with a clean manifest
  When add-llamacpp-version.sh v0.6.0 123 succeeds
  Then the commit subject is "Add llama.cpp v0.6.0 support"
```

**The commit body names the issue**

```gherkin
Scenario: The commit body names the issue
  Given a repository with a clean manifest
  When add-llamacpp-version.sh v0.6.0 123 succeeds
  Then the commit body is "Refs #123"
```

**Unrelated staged changes stay out of the commit**

```gherkin
Scenario: Unrelated staged changes stay out of the commit
  Given README.md has a staged change
  When add-llamacpp-version.sh v0.6.0 123 succeeds
  Then README.md is still staged and is not in the new commit
```

**The version file path is the last line of stdout**

```gherkin
Scenario: The version file path is the last line of stdout
  Given a repository with a clean manifest
  When add-llamacpp-version.sh v0.6.0 123 succeeds
  Then the last line of stdout is conf/llamacpp-v0.6.0.env
```

**A failed commit leaves no trace**

```gherkin
Scenario: A failed commit leaves no trace
  Given a pre-commit hook that rejects every commit
  When add-llamacpp-version.sh v0.6.0 123 runs
  Then it exits 1, the manifest is unchanged and conf/llamacpp-v0.6.0.env does not exist
```

**A failed manifest update leaves no trace**

```gherkin
Scenario: A failed manifest update leaves no trace
  Given release_manifest_tool.sh --add fails
  When add-llamacpp-version.sh v0.6.0 123 runs
  Then it exits 1, the manifest is unchanged and conf/llamacpp-v0.6.0.env does not exist
```

The script never overwrites work (my call). It stops if the version file already exists, if the manifest already lists the version, or if the manifest has uncommitted changes that the commit would sweep up.

**An existing version file stops the script**

```gherkin
Scenario: An existing version file stops the script
  Given conf/llamacpp-v0.6.0.env exists
  When add-llamacpp-version.sh v0.6.0 123 runs
  Then it exits 1 and that file is unchanged
```

**A version already in the manifest stops the script**

```gherkin
Scenario: A version already in the manifest stops the script
  Given the llama-cpp list already holds llamacpp-v0.6.0
  When add-llamacpp-version.sh v0.6.0 123 runs
  Then it exits 1 and no file is written
```

**Uncommitted manifest changes stop the script**

```gherkin
Scenario: Uncommitted manifest changes stop the script
  Given build-conf/project-release.yaml has an uncommitted change
  When add-llamacpp-version.sh v0.6.0 123 runs
  Then it exits 1 and the manifest keeps that change only
```

Cleaning up after a failed run never makes things worse, and says what it could not undo.

**An index that cannot be restored is reported**

```gherkin
Scenario: An index that cannot be restored is reported
  Given a commit hook that locks the index and rejects the commit
  When add-llamacpp-version.sh v0.6.0 123 runs
  Then stderr says the files may still be staged and names them
```

**A manifest that cannot be restored is not emptied**

```gherkin
Scenario: A manifest that cannot be restored is not emptied
  Given the commit is rejected and reading the manifest from HEAD fails
  When add-llamacpp-version.sh v0.6.0 123 runs
  Then the manifest is not empty
```

**A manifest that cannot be restored is reported**

```gherkin
Scenario: A manifest that cannot be restored is reported
  Given the commit is rejected and reading the manifest from HEAD fails
  When add-llamacpp-version.sh v0.6.0 123 runs
  Then stderr says the manifest was not restored
```

## open-issue-pr.sh

The script pushes the current branch to `origin` and opens a pull request from it into the base branch. It knows nothing about llama.cpp. The title is the issue's title and the body is `Refs #<issue>`, which names the issue as `CONTRIBUTING.md` requires. Title and body are passed to `gh` as data and never evaluated.

**The current branch is pushed**

```gherkin
Scenario: The current branch is pushed
  Given the current branch is an issue branch with one new commit
  When open-issue-pr.sh 123 releases/release-1.2.0 runs
  Then origin has that branch at the same commit
```

**The pull request head is the current branch**

```gherkin
Scenario: The pull request head is the current branch
  Given the current branch is add-targets/issue-123-add-llama-cpp-v0-6-0
  When open-issue-pr.sh 123 releases/release-1.2.0 runs
  Then gh pr create receives that branch as head
```

**The pull request base is the given branch**

```gherkin
Scenario: The pull request base is the given branch
  Given an issue branch with one new commit
  When open-issue-pr.sh 123 releases/release-1.2.0 runs
  Then gh pr create receives releases/release-1.2.0 as base
```

**The pull request takes the issue title**

```gherkin
Scenario: The pull request takes the issue title
  Given issue 123 has the title "[Add llama.cpp]: v0.6.0"
  When open-issue-pr.sh 123 releases/release-1.2.0 runs
  Then gh pr create receives that title
```

**The pull request body names the issue**

```gherkin
Scenario: The pull request body names the issue
  Given a readable issue 123
  When open-issue-pr.sh 123 releases/release-1.2.0 runs
  Then gh pr create receives the body "Refs #123"
```

**Shell characters in a title are not evaluated**

```gherkin
Scenario: Shell characters in a title are not evaluated
  Given issue 125 has the title "Crash on $(reboot) start"
  When open-issue-pr.sh 125 releases/release-1.2.0 runs
  Then gh pr create receives that title unchanged
```

**The pull request URL is the last line of stdout**

```gherkin
Scenario: The pull request URL is the last line of stdout
  Given gh pr create prints a pull request URL
  When open-issue-pr.sh 123 releases/release-1.2.0 succeeds
  Then the last line of stdout is that URL
```

It stops before pushing when there is nothing sensible to open: no branch is checked out, the current branch is the base branch, the base branch is not on `origin`, it has no commits beyond the base on `origin`, or the issue cannot be read. A failed push or a failed `gh pr create` is reported as a failure. A branch already pushed stays pushed.

**A detached HEAD stops the script**

```gherkin
Scenario: A detached HEAD stops the script
  Given no branch is checked out
  When open-issue-pr.sh 123 releases/release-1.2.0 runs
  Then it exits 1 and nothing is pushed
```

**Running on the base branch stops the script**

```gherkin
Scenario: Running on the base branch stops the script
  Given the current branch is releases/release-1.2.0
  When open-issue-pr.sh 123 releases/release-1.2.0 runs
  Then it exits 1 and nothing is pushed
```

**A branch with no new commits stops the script**

```gherkin
Scenario: A branch with no new commits stops the script
  Given the current branch has no commits beyond origin's releases/release-1.2.0
  When open-issue-pr.sh 123 releases/release-1.2.0 runs
  Then it exits 1 and nothing is pushed
```

**A missing base branch stops the pull request script**

```gherkin
Scenario: A missing base branch stops the pull request script
  Given origin has no branch releases/release-9.9.9
  When open-issue-pr.sh 123 releases/release-9.9.9 runs
  Then it exits 1 and nothing is pushed
```

**An unreadable issue stops the pull request script**

```gherkin
Scenario: An unreadable issue stops the pull request script
  Given gh issue view fails for issue 999
  When open-issue-pr.sh 999 releases/release-1.2.0 runs
  Then it exits 1 and nothing is pushed
```

**A failed push opens no pull request**

```gherkin
Scenario: A failed push opens no pull request
  Given origin rejects the push
  When open-issue-pr.sh 123 releases/release-1.2.0 runs
  Then it exits 1 and gh pr create is not called
```

**A failed pull request creation is reported**

```gherkin
Scenario: A failed pull request creation is reported
  Given gh pr create fails
  When open-issue-pr.sh 123 releases/release-1.2.0 runs
  Then it exits 1
```

**A pushed branch stays pushed**

```gherkin
Scenario: A pushed branch stays pushed
  Given gh pr create fails after the push
  When open-issue-pr.sh 123 releases/release-1.2.0 runs
  Then origin still has the branch
```

No script pushes to `main`. The pull request script refuses to run there, and pushes the current branch to the branch of the same name on `origin`, naming both ends, so that git configuration cannot redirect the push.

**Running on main stops the script**

```gherkin
Scenario: Running on main stops the script
  Given the current branch is main with a commit beyond origin's releases/release-1.2.0
  When open-issue-pr.sh 123 releases/release-1.2.0 runs
  Then it exits 1 and origin's main is unchanged
```

**A branch that tracks main is pushed to its own name**

```gherkin
Scenario: A branch that tracks main is pushed to its own name
  Given an issue branch that tracks origin's main and push.default is upstream
  When open-issue-pr.sh 123 releases/release-1.2.0 runs
  Then origin's main is unchanged
```

**A push mapping cannot redirect the push to main**

```gherkin
Scenario: A push mapping cannot redirect the push to main
  Given remote.origin.push maps the issue branch to main
  When open-issue-pr.sh 123 releases/release-1.2.0 runs
  Then origin's main is unchanged
```

## What's left to the builder

- How the scripts split into functions and shared files, within the project's coding standards.
- Message wording.
- Test fixtures and how `gh`, `curl` and `git ls-remote` are stubbed.
