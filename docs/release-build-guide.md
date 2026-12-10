# Release build guide

## Usage

The script `.cicd/scripts/build-release-images.sh` builds every image of a release from the release manifest, `build-conf/project-release.yaml`, and can be used as an approval gate before images are pushed.
It works out every combination of the llama.cpp, ROCm and architecture values the manifest lists, asks the matrix hook about each one, resolves the image tags of each remaining combination, builds the images one after another, and pushes them when asked to.
Run it from anywhere; it changes to the repository root that holds it.

Command line: `.cicd/scripts/build-release-images.sh [--pin-llamacpp <value>] [--pin-rocm <value>] [--pin-arch <value>] [--push] [--overwrite-existing] [--dry-run] [--verbose] [-h|--help]`

| Flag | Meaning |
|---|---|
| `--pin-llamacpp <value>` | Build only this llama.cpp value; it must be listed in the manifest and may be given once. |
| `--pin-rocm <value>` | Build only this ROCm value; it must be listed in the manifest and may be given once. |
| `--pin-arch <value>` | Build only this architecture value; it must be listed in the manifest and may be given once. |
| `--push` | Push each built image with all of its tags, after every build succeeded. |
| `--overwrite-existing` | Pass `--overwrite-existing` to the push script; it is only allowed together with `--push`. |
| `--dry-run` | List what would be built and, with `--push`, what would be pushed, without building or pushing anything. |
| `--verbose` | Explain each skipped combination, and pass `--verbose` to each real `build-rocm.sh` call. |
| `-h`, `--help` | Print the usage and exit 0. |

A pin takes the text the manifest lists; a part of a value, such as `amd-10.1`, is not a listed value and stops the run.
A pin value that starts with a dash is treated as a missing value, so the next flag is never taken as the pin.

Reading the manifest needs yq v4 on the `PATH`, because `scripts/release_manifest_tool.sh` calls it.

Build every image of the release: `.cicd/scripts/build-release-images.sh`

List the images without building them: `.cicd/scripts/build-release-images.sh --dry-run`

Build one ROCm version and push it: `.cicd/scripts/build-release-images.sh --pin-rocm amd-10.1.0 --push`

## Order of work

1. The script works out the combinations from the manifest and the pins, and stops when a pin is not listed or an axis has no values.
2. Each combination is checked with the matrix hook; a skipped combination is left out, and a failed check stops the run before any build.
3. Each remaining combination is resolved with `build-rocm.sh --dry-run` to find its image tags; a failed resolution, or two combinations that share a tag, stops the run before any build.
4. With `--push`, the push script is asked with `--check` about every image; a refused image stops the run before any build.
5. Every image is built, one after another; a failed build does not stop the others, and the run fails at the end listing every failed build.
6. With `--push`, and only when every build succeeded, the push script pushes each image with all of its tags, and the run fails at the end listing every failed push.

Editing files or switching branches while a run is in progress is not supported, because the run reads the manifest, the configuration files and the hooks as it goes.

## Exit status

| Status | Meaning |
|---|---|
| 0 | Every step succeeded; skipped combinations do not make the run fail. |
| 1 | A check, a build or a push failed, or the run was interrupted by a signal. |
| 2 | The command line was wrong. |

An interrupt (`INT`) or termination (`TERM`) signal stops the run with status 1.
The closing report on standard error then lists the images pushed, the pushes that failed and the images not confirmed, so an interrupted push run shows where every image stands.

## Matrix hook

`MATRIX_SCRIPT` names the script that says whether a combination is compatible; it defaults to `.cicd/scripts/check-matrix.sh`, and a relative path is taken from the repository root.

The script is called once per combination as `$MATRIX_SCRIPT --llamacpp <value> --rocm <value> --arch <value>`, with the values as the manifest lists them.
It must only read, because it also runs in a dry run.

| Status | Meaning |
|---|---|
| 0 | Compatible; the combination is built. |
| 3 | Incompatible; the combination is skipped, and its reason on stderr is shown only with `--verbose`. |
| other | The check itself failed; the run stops before any build and the hook's stderr is shown. |

Hooks are given no standard input, and their standard output is sent to stderr, so it cannot mix into the dry run listing; the push script is treated the same way.
Each `build-rocm.sh` call is also given no standard input, so no child of the run can consume input meant for the release script.

The default hook is a stub that approves every combination and says on stderr that no matrix check was done.
A run that skips every combination fails, so an empty set is never approved.

## Push script

`IMAGE_PUSH_SCRIPT` names the script that pushes images; it defaults to `.cicd/scripts/push-image.sh`, and a relative path is taken from the repository root.

The script is called as `$IMAGE_PUSH_SCRIPT [--check] [--overwrite-existing] <image:tag> [<image:tag> ...]`, with all the tags of one image in one call.
With `--check` the script pushes nothing and only says whether the push would be allowed; exit status 0 means allowed, and any other status refuses the image.
Every image is checked before the first build, and a dry run with `--push` makes the same checks.
Exit status 0 from a push means the image was pushed; any other status counts as a failed push.

A push script must refuse to push an image when one of its version tags already exists in the registry, unless it is given `--overwrite-existing`; a refusal pushes none of that image's tags.
`latest` and `-dev` tags may always be overwritten, because they are meant to move.

A push script path that does not exist only produces a warning that nothing will be pushed, and the images are still built; the same warning is repeated after the builds, saying that nothing was pushed.
A push script that exists but is not executable stops the run before any build.

The default push script is a stub that pushes nothing and succeeds; it says on stderr that nothing was pushed, and it exists for testing until issue #56 supplies the real push script.
The caller must log in to the registry before running a push, because the script does not do it.

## Tests

The suites `tests/test_cicd_release_*.sh` cover this script and its library files; they use stub build and hook scripts and throwaway fixtures.
None of them needs Docker or a GPU, and none starts a real image build.
