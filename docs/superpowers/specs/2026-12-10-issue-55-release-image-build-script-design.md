# Release Image Build Script: Design

Date: 2026-12-10

## Intent

A release is a set of images: the combinations of llama.cpp version, ROCm version and GPU architecture that `build-conf/project-release.yaml` lists. Building them means running `scripts/build-rocm.sh` once per combination by hand. This design adds one script that builds them all and can be used as an approval gate: it succeeds only when every image it set out to build was built. It is the design for issue #55, a child of #31.

## Goals

- One command builds every image of a release, or a pinned part of it.
- A failure anywhere is loud and ends in a non-zero exit.
- A mistake in a configuration file shows up before any long build starts.
- The compatibility check and the push can be swapped without changing this script.

## Non-goals

- The real compatibility matrix check (#28).
- The real push script (#56).
- New parameters for `build-rocm.sh` (#58). This script passes it today's `--*-env` path flags.
- Build numbers in dev image versions (#57).
- Testing that a built image runs. The build host has no AMD GPU; a merge gate on the pull request, requiring an uploaded test report, is being considered separately.
- Registry credentials. The caller logs in before the run.
- A `latest` option. `build-rocm.sh` keeps deciding which tags an image gets.
- Checking before the builds that the llama.cpp tag or the ROCm base image exists. A missing one fails that build.
- Editing the manifest or `conf/`, or switching branches, during a run. This is unsupported: each build reads the files again, but the push uses the tags worked out at the start.

## Anti-goals

These would make the work a failure even if it ran:

- A successful exit when an image failed to build, or when nothing was built.
- Part of a release pushed when one of its builds failed.
- A second copy of the image naming or tagging rules.

## Approaches

The approaches differ in how the script learns each image's name and tags.

| Approach | Trade-off |
|---|---|
| **A. Resolve every image with `build-rocm.sh --dry-run` first (chosen)** | A broken configuration shows up in seconds and naming stays in one place. One extra quick run per image. |
| B. Read the tags from each real build's output | No extra run, but tags must be picked out of a long Docker log and a configuration error surfaces late. |
| C. Compose the image names in the new script | Simple, but duplicates the naming and `-dev` rules, which would drift apart. |

## Constraints

- Bash, in `.cicd/scripts/build-release-images.sh`, with tests in `tests/`.
- The manifest is read with `scripts/release_manifest_tool.sh --list`, which needs `yq` v4.
- A manifest value `X` names the file `conf/X.env`. The axis-neutral file is `conf/build-config.env`.
- Tags are read from the `--tag` lines `build-rocm.sh --dry-run` prints.
- The script acts on the repository that contains it, from any directory.
- Automated tests never start a real Docker build.

## Command

```
.cicd/scripts/build-release-images.sh [--pin-llamacpp <value>] [--pin-rocm <value>] [--pin-arch <value>] [--push] [--overwrite-existing] [--dry-run] [--verbose] [-h|--help]
```

Exit status is 0 on success, 2 for wrong arguments and 1 for a failed check, build or push. Messages and reports go to stderr, and stdout carries only the dry run listing and what `build-rocm.sh` and Docker print.

**Reports go to stderr**

```gherkin
Scenario: Reports go to stderr
  Given one of two builds fails
  When the script runs
  Then the failure report is on stderr and not on stdout
```

`-h` or `--help` prints usage and exits 0, as `build-rocm.sh` does.

**Help prints usage**

```gherkin
Scenario: Help prints usage
  Given any release
  When the script runs with --help
  Then it exits 0 with usage on stdout
```


An unknown argument, a pin without a value and a pin given twice are usage errors (the last is my call).

**An unknown argument is a usage error**

```gherkin
Scenario: An unknown argument is a usage error
  Given a release with one image
  When the script runs with --tag-latest
  Then it exits 2 with usage on stderr
```

**A pin without a value is a usage error**

```gherkin
Scenario: A pin without a value is a usage error
  Given a release with one image
  When the script runs with --pin-rocm as the last argument
  Then it exits 2 with usage on stderr
```

**A repeated pin is a usage error**

```gherkin
Scenario: A repeated pin is a usage error
  Given the manifest lists amd-7.14.1 and amd-10.1.0
  When the script runs with --pin-rocm amd-7.14.1 --pin-rocm amd-10.1.0
  Then it exits 2 with usage on stderr
```

A pin value that starts with `-` is a missing value.

**A pin followed by a flag is a usage error**

```gherkin
Scenario: A pin followed by a flag is a usage error
  Given a release with one image
  When the script runs with --pin-rocm --push
  Then it exits 2 with usage on stderr
```

## Which images are built

Without pins, the script builds every combination of the three `support` lists. A pin fixes its axis to one value, and every combination of the unpinned axes is built with it. A pin takes the text the manifest lists.

**Every combination is built without pins**

```gherkin
Scenario: Every combination is built without pins
  Given one llama.cpp version, two ROCm versions and two architectures in the manifest
  When the script runs
  Then build-rocm.sh builds four images, one per combination
```

**A pinned axis uses only its value**

```gherkin
Scenario: A pinned axis uses only its value
  Given the manifest lists amd-7.14.1 and amd-10.1.0 and two architectures
  When the script runs with --pin-rocm amd-10.1.0
  Then two images are built, both with conf/amd-10.1.0.env
```

**Three pins build one image**

```gherkin
Scenario: Three pins build one image
  Given a manifest with several values on every axis
  When the script runs with all three pins
  Then exactly the pinned combination is built
```

A pinned value the manifest does not list, or an axis with no values, stops the run before anything else happens.

**A pin outside the manifest stops the run**

```gherkin
Scenario: A pin outside the manifest stops the run
  Given the manifest does not list amd-10.2.0
  When the script runs with --pin-rocm amd-10.2.0
  Then it exits 1 naming amd-10.2.0 and nothing is built
```

**A bad pin is found before anything else**

```gherkin
Scenario: A bad pin is found before anything else
  Given the manifest does not list amd-10.2.0
  When the script runs with --pin-rocm amd-10.2.0
  Then neither the matrix hook nor build-rocm.sh is called
```

**An empty axis stops the run**

```gherkin
Scenario: An empty axis stops the run
  Given the manifest lists no architecture
  When the script runs
  Then it exits 1 and nothing is built
```

A manifest that cannot be read stops the run, even if the tool printed some values first.

**A failing manifest tool stops the run**

```gherkin
Scenario: A failing manifest tool stops the run
  Given the manifest tool prints a value and exits 1
  When list_axis_values runs
  Then it fails
```

## Order of work

1. Work out the combinations from the manifest and the pins.
2. Check each against the matrix hook.
3. Resolve each remaining image with `build-rocm.sh --dry-run`.
4. With `--push`, ask the push script whether each image may be pushed.
5. Build every image.
6. Push, when asked and when every build succeeded.

**Without MATRIX_SCRIPT the default hook is used**

```gherkin
Scenario: Without MATRIX_SCRIPT the default hook is used
  Given MATRIX_SCRIPT is not set
  When the script runs with --dry-run
  Then stderr holds the default hook's warning that no check was done
```

## Matrix hook

`MATRIX_SCRIPT` names the script that says whether a combination is compatible. It defaults to `.cicd/scripts/check-matrix.sh`; a relative path is taken from the repository root (my call). It is called once per combination:

```
$MATRIX_SCRIPT --llamacpp <value> --rocm <value> --arch <value>
```

The values are as the manifest lists them. It must only read, since it also runs in a dry run. Exit status 0 means compatible, 3 means incompatible with the reason on stderr, and anything else means the check itself failed. Status 1 is deliberately not "incompatible", because a script that simply breaks often exits 1.

**The hook receives the manifest values**

```gherkin
Scenario: The hook receives the manifest values
  Given the combination llamacpp-v0.5.0, amd-10.1.0 and amd-gfx1200
  When the script checks it
  Then MATRIX_SCRIPT receives --llamacpp llamacpp-v0.5.0 --rocm amd-10.1.0 --arch amd-gfx1200
```

**The hook runs in a dry run**

```gherkin
Scenario: The hook runs in a dry run
  Given a release with one image
  When the script runs with --dry-run
  Then MATRIX_SCRIPT is called once
```

**A relative hook path is taken from the repository root**

```gherkin
Scenario: A relative hook path is taken from the repository root
  Given MATRIX_SCRIPT is a path relative to the repository root and the current directory is elsewhere
  When the script runs
  Then that hook is called
```

The hook's stderr is shown to the caller, except the reason for a skip without `--verbose`. Its stdout is sent to stderr, so it cannot mix into the dry run listing.

**Hook warnings are shown**

```gherkin
Scenario: Hook warnings are shown
  Given the hook exits 0 and writes a warning to stderr
  When the script runs
  Then stderr holds the warning
```

**Hook errors are shown**

```gherkin
Scenario: Hook errors are shown
  Given the hook exits 1 and writes a message to stderr
  When the script runs
  Then stderr holds the message
```

**Hook output stays out of the listing**

```gherkin
Scenario: Hook output stays out of the listing
  Given the hook writes a line to stdout
  When the script runs with --dry-run
  Then stdout holds only build lines
```

An incompatible combination is skipped. It is reported, with the hook's reason, only with `--verbose`.

**An incompatible combination is not built**

```gherkin
Scenario: An incompatible combination is not built
  Given the hook exits 3 for one of two combinations
  When the script runs
  Then only the other is built
```

**A skip does not fail the run**

```gherkin
Scenario: A skip does not fail the run
  Given the hook exits 3 for one of two combinations and the other builds
  When the script runs
  Then it exits 0
```

**A skip is silent by default**

```gherkin
Scenario: A skip is silent by default
  Given the hook exits 3 with a reason for one combination
  When the script runs without --verbose
  Then stderr holds neither the combination nor the reason
```

**A skip is reported with --verbose**

```gherkin
Scenario: A skip is reported with --verbose
  Given the hook exits 3 with a reason for one combination
  When the script runs with --verbose
  Then stderr names the combination and gives the reason
```

A gate must not approve an empty set, so the run fails when every combination is skipped. A failed or missing hook also fails the run, before any build.

**Nothing left to build fails the run**

```gherkin
Scenario: Nothing left to build fails the run
  Given the hook exits 3 for every combination
  When the script runs
  Then it exits 1 saying nothing is left to build
```

**A failed check stops the run**

```gherkin
Scenario: A failed check stops the run
  Given the hook exits 2 for the second combination
  When the script runs
  Then it exits 1 and nothing is built
```

**A hook that exits 1 is a failed check**

```gherkin
Scenario: A hook that exits 1 is a failed check
  Given the hook exits 1 for a combination
  When the script runs
  Then it exits 1 and nothing is built
```

**A missing hook script stops the run**

```gherkin
Scenario: A missing hook script stops the run
  Given MATRIX_SCRIPT names a file that does not exist
  When the script runs
  Then it exits 1 and nothing is built
```

The default hook is a stub until #28 supplies the real check. It approves every combination and says that no check was done. Rejecting everything would stop all builds.

**The default hook approves**

```gherkin
Scenario: The default hook approves
  Given MATRIX_SCRIPT is not set
  When check-matrix.sh runs for a combination
  Then it exits 0
```

**The default hook warns that nothing was checked**

```gherkin
Scenario: The default hook warns that nothing was checked
  Given MATRIX_SCRIPT is not set
  When check-matrix.sh runs for a combination
  Then stderr says no matrix check was done
```

## Resolving the images

Each remaining combination is resolved with `build-rocm.sh --dry-run`, which gives the image's tags. A combination that cannot be resolved stops the run before any build. All of them are tried first, so one run reports every bad configuration (my call).

**Tags come from build-rocm.sh**

```gherkin
Scenario: Tags come from build-rocm.sh
  Given a release version 1.2.0 with is_dev true
  When the script runs with --dry-run against the real build-rocm.sh
  Then each image is listed with the tag build-rocm.sh prints for it, ending in :1.2.0-dev
```

**A configuration error stops before any build**

```gherkin
Scenario: A configuration error stops before any build
  Given the second combination fails build-rocm.sh --dry-run
  When the script runs
  Then it exits 1 and nothing is built
```

**Every configuration error is reported**

```gherkin
Scenario: Every configuration error is reported
  Given two combinations fail build-rocm.sh --dry-run
  When the script runs
  Then stderr names both
```

Two combinations that resolve to the same tag would overwrite each other, so that also stops the run (my call).

**A shared tag stops the run**

```gherkin
Scenario: A shared tag stops the run
  Given two combinations resolve to the same image tag
  When the script runs
  Then it exits 1 naming the tag and nothing is built
```

A `--tag` line that is not exactly a flag and one image reference, for example because a configuration value ends in a space, is a configuration error.

**A malformed tag line is a configuration error**

```gherkin
Scenario: A malformed tag line is a configuration error
  Given build-rocm.sh prints a tag line with a space inside the reference
  When resolve_image_tags runs
  Then it fails
```

## Building

Images are built one at a time. A failed build does not stop the others. When all have been tried, the script exits 1 and lists every failure.

**A failed build does not stop the rest**

```gherkin
Scenario: A failed build does not stop the rest
  Given the first of two builds fails
  When the script runs
  Then the second is still built
```

**Any failed build fails the run**

```gherkin
Scenario: Any failed build fails the run
  Given one of two builds fails
  When the script runs
  Then it exits 1
```

**Every failed build is listed**

```gherkin
Scenario: Every failed build is listed
  Given two of three builds fail
  When the script runs
  Then the closing report on stderr names both combinations
```

**All builds succeeding exits 0**

```gherkin
Scenario: All builds succeeding exits 0
  Given every build succeeds
  When the script runs
  Then it exits 0
```

Builds run one after another.

**Images are built one at a time**

```gherkin
Scenario: Images are built one at a time
  Given a release with two images
  When the script runs
  Then the second build starts after the first has ended
```

An interrupt or termination signal stops the whole run, with exit status 1 (my call). It is not counted as one failed build.

**An interrupt stops the run**

```gherkin
Scenario: An interrupt stops the run
  Given the first of two builds is interrupted with SIGINT
  When the script runs
  Then the second build is not started
```

**An interrupted run does not succeed**

```gherkin
Scenario: An interrupted run does not succeed
  Given a build is interrupted with SIGINT
  When the script runs
  Then it exits 1
```

**A termination signal stops the run**

```gherkin
Scenario: A termination signal stops the run
  Given the script receives SIGTERM during the first of two builds
  When that build ends
  Then the second build is not started
```

`--verbose` is also passed to `build-rocm.sh` for each real build (my call).

**Verbose reaches the build**

```gherkin
Scenario: Verbose reaches the build
  Given a release with one image
  When the script runs with --verbose
  Then the real build-rocm.sh call includes --verbose
```

Hooks and builds are given no standard input.

**Hooks and builds receive no input**

```gherkin
Scenario: Hooks and builds receive no input
  Given data is piped into the script and the hooks and builds read standard input
  When the script runs with --push
  Then they receive nothing
```

**An interrupt is not counted as a failed build**

```gherkin
Scenario: An interrupt is not counted as a failed build
  Given the first of two builds is interrupted with SIGINT
  When the script runs
  Then stderr reports no failed build
```

## Pushing

With `--push`, and only when every build succeeded, the script calls the push script once per image with all of that image's tags:

```
$IMAGE_PUSH_SCRIPT [--overwrite-existing] <image:tag> [<image:tag> ...]
```

`IMAGE_PUSH_SCRIPT` defaults to `.cicd/scripts/push-image.sh`, with relative paths taken as for the matrix hook. Exit status 0 means the image was pushed. A failed push does not stop the others, and the script then exits 1 listing every failure.

**Each image is pushed with its tags**

```gherkin
Scenario: Each image is pushed with its tags
  Given two images with two tags each and every build succeeding
  When the script runs with --push
  Then IMAGE_PUSH_SCRIPT is called twice without --check, each time with one image's two tags
```

**A relative push path is taken from the repository root**

```gherkin
Scenario: A relative push path is taken from the repository root
  Given IMAGE_PUSH_SCRIPT is a path relative to the repository root and the current directory is elsewhere
  When the script runs with --push
  Then that script is called
```

**Nothing is pushed without --push**

```gherkin
Scenario: Nothing is pushed without --push
  Given every build succeeds
  When the script runs
  Then IMAGE_PUSH_SCRIPT is not called
```

**A failed build prevents all pushing**

```gherkin
Scenario: A failed build prevents all pushing
  Given one of two builds fails
  When the script runs with --push
  Then IMAGE_PUSH_SCRIPT is only ever called with --check
```

**A failed push does not stop the rest**

```gherkin
Scenario: A failed push does not stop the rest
  Given the push of the first of two images fails
  When the script runs with --push
  Then the second image is still pushed
```

**A failed push fails the run**

```gherkin
Scenario: A failed push fails the run
  Given one push fails
  When the script runs with --push
  Then it exits 1 naming that image
```

**Every failed push is listed**

```gherkin
Scenario: Every failed push is listed
  Given two of three pushes fail
  When the script runs with --push
  Then the closing report on stderr names both images
```

The push script is checked before the builds, and also in a dry run with `--push`, rather than hours later (my call).

A push script that does not exist is a warning, not a failure: the images are built, nothing is pushed, and the run succeeds if the builds did. The warning is given before the builds and repeated after them, so a long build log does not bury it (my call).

**A missing push script is warned about before building**

```gherkin
Scenario: A missing push script is warned about before building
  Given IMAGE_PUSH_SCRIPT names a file that does not exist
  When the script runs with --push
  Then stderr warns before the first build that nothing will be pushed
```

**The warning is repeated after the builds**

```gherkin
Scenario: The warning is repeated after the builds
  Given IMAGE_PUSH_SCRIPT names a file that does not exist
  When the script runs with --push
  Then stderr warns after the last build that nothing was pushed
```

**A missing push script does not stop the builds**

```gherkin
Scenario: A missing push script does not stop the builds
  Given IMAGE_PUSH_SCRIPT names a file that does not exist and a release with two images
  When the script runs with --push
  Then both images are built
```

**A missing push script does not fail the run**

```gherkin
Scenario: A missing push script does not fail the run
  Given IMAGE_PUSH_SCRIPT names a file that does not exist and every build succeeds
  When the script runs with --push
  Then it exits 0
```

A push script that exists but is not executable stops the run before any build.

**A push script that is not executable stops the run early**

```gherkin
Scenario: A push script that is not executable stops the run early
  Given IMAGE_PUSH_SCRIPT names a file that is not executable
  When the script runs with --push
  Then it exits 1 and nothing is built
```

**A dry run warns about a missing push script**

```gherkin
Scenario: A dry run warns about a missing push script
  Given IMAGE_PUSH_SCRIPT names a file that does not exist
  When the script runs with --dry-run --push
  Then stderr warns that nothing will be pushed
```

**A dry run lists no push without a push script**

```gherkin
Scenario: A dry run lists no push without a push script
  Given IMAGE_PUSH_SCRIPT names a file that does not exist
  When the script runs with --dry-run --push
  Then stdout has no push line
```

**A dry run rejects a push script that is not executable**

```gherkin
Scenario: A dry run rejects a push script that is not executable
  Given IMAGE_PUSH_SCRIPT names a file that is not executable
  When the script runs with --dry-run --push
  Then it exits 1
```

The default push script is a stub until #56 supplies the real one. It is mainly for testing, so it reports success. It still says on stderr that nothing was pushed (my call).

**The default push script succeeds**

```gherkin
Scenario: The default push script succeeds
  Given IMAGE_PUSH_SCRIPT is not set
  When push-image.sh runs with an image tag
  Then it exits 0
```

**The default push script says nothing was pushed**

```gherkin
Scenario: The default push script says nothing was pushed
  Given IMAGE_PUSH_SCRIPT is not set
  When push-image.sh runs with an image tag
  Then stderr says nothing was pushed
```

A push script must refuse to push an image when one of its version tags already exists in the registry, unless it is given `--overwrite-existing`. A refusal pushes none of that image's tags and exits non-zero, so it counts as a failed push. `latest` and `-dev` tags are meant to move and may always be overwritten (my call for `latest`; `-dev` follows from releases staying mutable while `is_dev` is true). The registry check is built and tested in #56. This script only passes the flag on.

**The overwrite flag is passed to the push script**

```gherkin
Scenario: The overwrite flag is passed to the push script
  Given a release with one image
  When the script runs with --push --overwrite-existing
  Then IMAGE_PUSH_SCRIPT receives --overwrite-existing before the tags
```

**No overwrite flag is passed by default**

```gherkin
Scenario: No overwrite flag is passed by default
  Given a release with one image
  When the script runs with --push
  Then IMAGE_PUSH_SCRIPT does not receive --overwrite-existing
```

**The overwrite flag without --push is a usage error**

```gherkin
Scenario: The overwrite flag without --push is a usage error
  Given a release with one image
  When the script runs with --overwrite-existing and without --push
  Then it exits 2 with usage on stderr
```

**The default push script accepts the overwrite flag**

```gherkin
Scenario: The default push script accepts the overwrite flag
  Given IMAGE_PUSH_SCRIPT is not set
  When push-image.sh runs with --overwrite-existing and an image tag
  Then it exits 0
```

### Checking before the builds

So that a refusal does not surface after hours of building, the push script is first asked about each image:

```
$IMAGE_PUSH_SCRIPT --check [--overwrite-existing] <image:tag> [<image:tag> ...]
```

`--check` pushes nothing. Exit status 0 means the push would be allowed. Any other status stops the run before any build. Every image is checked first, so one run reports every refusal (my call). A dry run with `--push` makes the same checks.

**Each image is checked before the first build**

```gherkin
Scenario: Each image is checked before the first build
  Given a release with two images
  When the script runs with --push
  Then IMAGE_PUSH_SCRIPT is called with --check for both before the first build
```

**A refused check stops the run before building**

```gherkin
Scenario: A refused check stops the run before building
  Given the check of one image fails
  When the script runs with --push
  Then it exits 1 and nothing is built
```

**Every refused check is reported**

```gherkin
Scenario: Every refused check is reported
  Given the checks of two images fail
  When the script runs with --push
  Then stderr names both
```

**The check receives the overwrite flag**

```gherkin
Scenario: The check receives the overwrite flag
  Given a release with one image
  When the script runs with --push --overwrite-existing
  Then IMAGE_PUSH_SCRIPT receives --check --overwrite-existing before the tags
```

**A dry run reports a refused check**

```gherkin
Scenario: A dry run reports a refused check
  Given the check of one image fails
  When the script runs with --dry-run --push
  Then it exits 1 naming that image
```

**The default push script allows the check**

```gherkin
Scenario: The default push script allows the check
  Given IMAGE_PUSH_SCRIPT is not set
  When push-image.sh runs with --check and an image tag
  Then it exits 0
```

### What was pushed

A push can fail part way through a release, so the closing report names the images that were pushed as well as those that were not. A rerun can then be narrowed with pins.

**The report names the pushed images**

```gherkin
Scenario: The report names the pushed images
  Given one of two pushes fails
  When the script runs with --push
  Then stderr lists the other image as pushed
```

**Without IMAGE_PUSH_SCRIPT the default push script is used**

```gherkin
Scenario: Without IMAGE_PUSH_SCRIPT the default push script is used
  Given IMAGE_PUSH_SCRIPT is not set
  When the script runs with --push
  Then stderr holds the default script's message that nothing was pushed
```

**The default push script is not reported missing**

```gherkin
Scenario: The default push script is not reported missing
  Given IMAGE_PUSH_SCRIPT is not set
  When the script runs with --push
  Then stderr does not say the push script does not exist
```

An interrupt or termination during the pushes still reports where each image stands.

**An interrupted push run names the pushed images**

```gherkin
Scenario: An interrupted push run names the pushed images
  Given the second of three pushes is interrupted
  When the script runs with --push
  Then stderr lists the first image as pushed
```

**An interrupted push run names the unconfirmed images**

```gherkin
Scenario: An interrupted push run names the unconfirmed images
  Given the second of three pushes is interrupted
  When the script runs with --push
  Then stderr lists the second and third images as not confirmed
```

## Dry run

`--dry-run` does steps 1 to 4 and then prints on stdout what would happen: one `build` line per image with its tags and, with `--push`, one `push` line per image (the line formats are my call).

```
build llamacpp-v0.5.0 amd-10.1.0 amd-gfx1200: ghcr.io/agenticsnz/llama.cpp-v0.5.0-amd-10.1.0-gfx1200:1.2.0-dev
push ghcr.io/agenticsnz/llama.cpp-v0.5.0-amd-10.1.0-gfx1200:1.2.0-dev
```

**A dry run lists each image**

```gherkin
Scenario: A dry run lists each image
  Given a release with two images
  When the script runs with --dry-run
  Then stdout has one build line per image with its tags
```

**A dry run builds nothing**

```gherkin
Scenario: A dry run builds nothing
  Given a release with two images
  When the script runs with --dry-run
  Then build-rocm.sh is only ever called with --dry-run
```

**A dry run with --push lists the pushes**

```gherkin
Scenario: A dry run with --push lists the pushes
  Given a release with two images
  When the script runs with --dry-run --push
  Then stdout has one push line per image
```

**A dry run pushes nothing**

```gherkin
Scenario: A dry run pushes nothing
  Given a release with two images
  When the script runs with --dry-run --push
  Then IMAGE_PUSH_SCRIPT is only ever called with --check
```

## Documentation

`docs/release-build-guide.md` describes the script for someone who has not read this design: its flags and exit statuses, the matrix hook contract and the push script contract. The README links to it (the location and contents are my call).

**The guide documents every flag**

```gherkin
Scenario: The guide documents every flag
  Given the flags the script's --help output lists
  When docs/release-build-guide.md is read
  Then it names each of them
```

**The guide documents the exit statuses**

```gherkin
Scenario: The guide documents the exit statuses
  Given docs/release-build-guide.md
  When its exit status table is read
  Then it has rows for 0, 1 and 2
```

**The guide documents the matrix hook contract**

```gherkin
Scenario: The guide documents the matrix hook contract
  Given docs/release-build-guide.md
  When its matrix hook section is read
  Then it gives MATRIX_SCRIPT, the three parameters and the meanings of statuses 0 and 3
```

**The guide documents the push script contract**

```gherkin
Scenario: The guide documents the push script contract
  Given docs/release-build-guide.md
  When its push script section is read
  Then it gives IMAGE_PUSH_SCRIPT, --check and --overwrite-existing
```

**The guide documents which tags may be overwritten**

```gherkin
Scenario: The guide documents which tags may be overwritten
  Given docs/release-build-guide.md
  When its push script section is read
  Then it says latest and -dev tags may always be overwritten
```

**The README links the guide**

```gherkin
Scenario: The README links the guide
  Given README.md
  When its links are read
  Then one points to docs/release-build-guide.md
```

**The guide names the signals that give status 1**

```gherkin
Scenario: The guide names the signals that give status 1
  Given docs/release-build-guide.md
  When its exit status section is read
  Then it names INT and TERM
```

**The guide names the yq requirement**

```gherkin
Scenario: The guide names the yq requirement
  Given docs/release-build-guide.md
  When it is read
  Then it says yq v4 is required
```

**The guide says how hook input and output are handled**

```gherkin
Scenario: The guide says how hook input and output are handled
  Given docs/release-build-guide.md
  When it is read
  Then it says hooks get no standard input and their standard output goes to stderr
```

## Running from elsewhere

**The script works from any directory**

```gherkin
Scenario: The script works from any directory
  Given the current directory is outside the repository
  When the script runs with --dry-run by its full path
  Then it lists the images of the repository holding it
```

## What's left to the builder

- How the script splits into functions and files, within the project's coding standards.
- Message wording.
- Test fixtures and how `build-rocm.sh` and the hooks are stubbed.
