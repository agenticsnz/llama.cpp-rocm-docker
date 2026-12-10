#!/usr/bin/env bash
# Builds every image of a release from the manifest, after checking each combination with the matrix hook.
# With --dry-run it lists the images and their tags instead of building; --push adds the push lines it would run.
# The phases run in the order of the release build guide: combinations, matrix check, tag resolution, push checks, builds, then pushes.
# Stdout carries only the dry run listing and the usage for --help; every other message goes to stderr.
set -euo pipefail
unset CDPATH

# Directory holding this script, read before the working directory changes.
script_directory="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
# Command line shown by --help and by usage errors, without the leading word Usage.
release_usage='.cicd/scripts/build-release-images.sh [--pin-llamacpp <value>] [--pin-rocm <value>] [--pin-arch <value>] [--push] [--overwrite-existing] [--dry-run] [--verbose] [-h|--help]'

source "$script_directory/script-args.sh"
source "$script_directory/release-arguments.sh"
source "$script_directory/release-combinations.sh"
source "$script_directory/release-hooks.sh"
source "$script_directory/release-images.sh"
source "$script_directory/release-report.sh"

# Reads the command line into the pin and switch variables; a wrong command line is a usage error with status 2.
apply_release_arguments "$@" || usage_error "Release arguments are wrong." "$release_usage"
if [ "$SHOW_HELP" = yes ]; then
    printf 'Usage: %s\n' "$release_usage"
    exit 0
fi

# Moves to the repository root, so that every relative path in the manifest and the hooks resolves from it.
cd "$script_directory/../.."
# Stops the run on an interrupt or a termination signal, so that a signal never lets the next build start.
trap 'exit 1' INT TERM

# Path of the matrix hook, taken from MATRIX_SCRIPT or the default stub when it is unset.
MATRIX_SCRIPT="$(resolve_hook_path "${MATRIX_SCRIPT:-}" .cicd/scripts/check-matrix.sh)"
[ -x "$MATRIX_SCRIPT" ] || check_failed "Matrix hook $MATRIX_SCRIPT is missing or not executable."

# Path of the push script, taken from IMAGE_PUSH_SCRIPT or the default stub when it is unset.
PUSH_SCRIPT="$(resolve_hook_path "${IMAGE_PUSH_SCRIPT:-}" .cicd/scripts/push-image.sh)"
# Whether pushing can run; a push script that does not exist turns it off with a warning, and one that is not executable stops the run.
PUSH_AVAILABLE=yes
if [ "$PUSH" = yes ] && [ ! -e "$PUSH_SCRIPT" ]; then
    PUSH_AVAILABLE=no
    echo "Warning: push script $PUSH_SCRIPT does not exist; nothing will be pushed." >&2
elif [ "$PUSH" = yes ] && [ ! -x "$PUSH_SCRIPT" ]; then
    check_failed "Push script $PUSH_SCRIPT is not executable."
fi

# Llama.cpp values of the release, narrowed to the pin when one was given; the function reports any failure itself.
llamacpp_values="$(list_axis_values llama-cpp "$PIN_LLAMACPP")" || exit 1
# ROCm values of the release, narrowed to the pin when one was given; the function reports any failure itself.
rocm_values="$(list_axis_values amd-rocm "$PIN_ROCM")" || exit 1
# Architecture values of the release, narrowed to the pin when one was given; the function reports any failure itself.
arch_values="$(list_axis_values amd-arch "$PIN_ARCH")" || exit 1

# Every combination of the three axes, one per array element, before the matrix check removes any.
mapfile -t all_combinations < <(list_combinations "$llamacpp_values" "$rocm_values" "$arch_values")

# Combinations the matrix hook accepts, in the order they were listed.
COMBINATIONS=()
# Llama.cpp, ROCm and architecture values of the combination being checked.
llamacpp=""
rocm=""
arch=""
# Exit status of the matrix hook for one combination; zero when it accepted it.
matrix_status=0
for combination in "${all_combinations[@]}"; do
    read -r llamacpp rocm arch <<< "$combination"
    matrix_status=0
    check_matrix "$MATRIX_SCRIPT" "$VERBOSE" "$llamacpp" "$rocm" "$arch" || matrix_status=$?
    case "$matrix_status" in
        0) COMBINATIONS+=("$combination") ;;
        3) ;;
        *) exit 1 ;;
    esac
done
if [ "${#COMBINATIONS[@]}" -eq 0 ]; then
    check_failed "Every combination is incompatible; nothing is left to build."
fi

# Image tags of each remaining combination, in the same order as COMBINATIONS.
IMAGE_TAGS=()
# Combinations whose dry run failed, reported together before the run stops.
RESOLVE_FAILURES=()
# Tags of one combination as the dry run printed them, separated by spaces.
tags=""
for combination in "${COMBINATIONS[@]}"; do
    if tags="$(resolve_image_tags "$combination")"; then
        IMAGE_TAGS+=("$tags")
    else
        RESOLVE_FAILURES+=("$combination")
    fi
done
if [ "${#RESOLVE_FAILURES[@]}" -gt 0 ]; then
    report_images "Configuration failed" "${RESOLVE_FAILURES[@]}"
    exit 1
fi

# Every tag of every image, one per line, so that a tag produced twice can be found.
all_tags="$(printf '%s\n' "${IMAGE_TAGS[@]}" | tr ' ' '\n')"
# Tag produced by more than one combination, empty when every tag is unique.
shared_tag=""
if shared_tag="$(find_shared_tag <<< "$all_tags")"; then
    check_failed "Two combinations would both produce the image tag $shared_tag; nothing was built."
fi

# Asks the push script about every image before any build, so a refused tag stops the run early; a dry run with --push makes the same checks.
if [ "$PUSH" = yes ] && [ "$PUSH_AVAILABLE" = yes ]; then
    # Combinations whose image the push script refuses, reported together before the run stops.
    REFUSALS=()
    # Tags of one image, split into separate words for the push script.
    image_tag_words=()
    for index in "${!COMBINATIONS[@]}"; do
        read -r -a image_tag_words <<< "${IMAGE_TAGS[index]}"
        if ! run_push_script "$PUSH_SCRIPT" yes "$OVERWRITE_EXISTING" "${image_tag_words[@]}"; then
            REFUSALS+=("${COMBINATIONS[index]}")
        fi
    done
    if [ "${#REFUSALS[@]}" -gt 0 ]; then
        report_images "Push refused" "${REFUSALS[@]}"
        exit 1
    fi
fi

# Lists each image and, with --push, each push when this is a dry run, then ends the run without building.
if [ "$DRY_RUN" = yes ]; then
    for index in "${!COMBINATIONS[@]}"; do
        printf 'build %s: %s\n' "${COMBINATIONS[index]}" "${IMAGE_TAGS[index]}"
    done
    if [ "$PUSH" = yes ] && [ "$PUSH_AVAILABLE" = yes ]; then
        for index in "${!COMBINATIONS[@]}"; do
            printf 'push %s\n' "${IMAGE_TAGS[index]}"
        done
    fi
    exit 0
fi

# Extra flags passed to every real build, which carry --verbose when the release run is verbose.
build_flags=()
if [ "$VERBOSE" = yes ]; then
    build_flags+=(--verbose)
fi

# Combinations whose real build failed, listed together once every build has been tried.
BUILD_FAILURES=()
# Builds run one after another in this shell, so an interrupt reaches the trap at once and no later build starts.
for index in "${!COMBINATIONS[@]}"; do
    if ! run_build_rocm "${COMBINATIONS[index]}" "${build_flags[@]}"; then
        BUILD_FAILURES+=("${COMBINATIONS[index]}")
    fi
done

# Repeats the push warning after the builds, so that a long build log does not bury it.
if [ "$PUSH" = yes ] && [ "$PUSH_AVAILABLE" = no ]; then
    echo "Warning: push script $PUSH_SCRIPT does not exist; nothing was pushed." >&2
fi
if [ "${#BUILD_FAILURES[@]}" -gt 0 ]; then
    report_images "Build failed" "${BUILD_FAILURES[@]}"
    exit 1
fi

# Combinations pushed, combinations whose push failed and combinations not yet confirmed, reported together at the end or when the run is interrupted.
PUSHED=()
PUSH_FAILURES=()
NOT_CONFIRMED=()
if [ "$PUSH" = yes ] && [ "$PUSH_AVAILABLE" = yes ]; then
    # Every combination starts unconfirmed; the one being pushed stays here until its push returns, so an interrupt lists it.
    NOT_CONFIRMED=("${COMBINATIONS[@]}")
    trap 'report_push_progress' EXIT
    for index in "${!COMBINATIONS[@]}"; do
        read -r -a image_tag_words <<< "${IMAGE_TAGS[index]}"
        if run_push_script "$PUSH_SCRIPT" no "$OVERWRITE_EXISTING" "${image_tag_words[@]}"; then
            PUSHED+=("${COMBINATIONS[index]}")
        else
            PUSH_FAILURES+=("${COMBINATIONS[index]}")
        fi
        NOT_CONFIRMED=("${NOT_CONFIRMED[@]:1}")
    done
    trap - EXIT
    report_push_progress
fi
if [ "${#PUSH_FAILURES[@]}" -gt 0 ]; then
    exit 1
fi
