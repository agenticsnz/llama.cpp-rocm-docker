#!/usr/bin/env bash
# Shared by tests/test_cicd_release_*.sh. Sourced, not run.
source "$(dirname "${BASH_SOURCE[0]}")/cicd_test_lib.sh"
# Keeps the generic fixture under a base_ name so the release fixture can extend it.
eval "base_$(declare -f new_fixture)"

# Writes one axis of the manifest, either as a list of values or as an empty list.
# The function emits the key and its values in the layout the manifest tool reads, indenting each value under the key.
# With no values it writes an empty list on one line, which is how an axis with nothing listed appears in the manifest.
# Parameters: $1 is the manifest key of the axis; $2 onwards are the values to list under it.
# Returns: status 0 after printing the axis text to standard output.
write_axis() {  # write_axis <manifest-key> [value...]
    # Manifest key of the axis being written.
    local axis="$1"; shift
    if [ "$#" -eq 0 ]; then printf '  %s: []\n' "$axis"; return; fi
    printf '  %s:\n' "$axis"; printf '    - %s\n' "$@"
}

# Writes a complete release manifest into the fixture manifest path using three axis value lists.
# The function emits the release version, the development flag and the support section, then one block per axis.
# Each argument is a space separated list, so the caller can supply several values or an empty string for none.
# Parameters: $1 is the llama.cpp values; $2 is the ROCm values; $3 is the architecture values.
# Returns: status 0 after the manifest file has been written.
write_manifest() {  # write_manifest "<llamacpp values>" "<rocm values>" "<arch values>"
    {
        printf 'release_version: "1.2.0"\nis_dev: true\nsupport:\n'
        write_axis llama-cpp $1; write_axis amd-rocm $2; write_axis amd-arch $3
    } > "$MANIFEST"
}

# Writes a stand-in build-rocm.sh into the fixture repository that records its arguments and behaves as configured.
# The stub reads the four configuration flags, records each call, and answers the dry run with tag lines from the environment.
# Real builds write start and end events, and can be made to fail, interrupt or read standard input through environment variables.
# Parameters: none. Returns: status 0 after the stub file has been written and made executable.
write_build_stub() {
    # Writes the stub body into the fixture build script path, quoting the heredoc so variables expand when the stub runs.
    cat > "$REPO/scripts/build-rocm.sh" <<'EOF'
#!/usr/bin/env bash
# Flag values read from the command line, one variable per flag.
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
# The combination string recorded for this call.
combination="$llamacpp $rocm $arch"
echo "$combination dry=$dry_run verbose=$verbose config=$config" >> "$LOG/build-rocm"
if [ "$dry_run" -eq 1 ]; then
    [[ " $STUB_DRY_FAIL " == *" $rocm "* ]] && { echo "bad configuration" >&2; exit 2; }
    # Image name for this combination, replaced by a shared name when a shared tag is requested.
    image="registry/image-$llamacpp-$rocm-$arch"
    [ -n "$STUB_SHARED_TAG" ] && image=registry/shared
    echo "--build-arg X=1"
    [ "$STUB_NO_TAG" = 1 ] && exit 0
    [ "$STUB_SPACED_TAG" = 1 ] && { echo "--tag $image :1.2.0-dev"; exit 0; }
    echo "--tag $image:1.2.0-dev"
    [ "$STUB_TWO_TAGS" = 1 ] && echo "--tag $image:latest"
    exit 0
fi
echo "start $combination" >> "$LOG/events"
echo "building $combination" >&2
[ "$STUB_READ_STDIN" = 1 ] && cat >> "$LOG/stdin"
[ "$STUB_INTERRUPT" = "$rocm" ] && { kill -INT "$PPID"; sleep 0.2; exit 1; }
[ "$STUB_TERMINATE" = "$rocm" ] && { kill -TERM "$PPID"; sleep 0.2; }
echo "end $combination" >> "$LOG/events"
[[ " $STUB_BUILD_FAIL " == *" $rocm "* ]] && exit 2
exit 0
EOF
    chmod +x "$REPO/scripts/build-rocm.sh"
}

# Writes the stand-in matrix hook and push script into the fixture bin directory.
# The matrix stub records its arguments and answers compatible, incompatible or failed as the environment directs.
# The push stub records its arguments and fails for the images named in its environment variables, separately for checks and pushes.
# Parameters: none. Returns: status 0 after both stubs have been written through write_stub.
write_hook_stubs() {
    write_stub matrix <<'EOF'
echo "$*" >> "$LOG/matrix"
echo matrix >> "$LOG/events"
[ "$STUB_READ_STDIN" = 1 ] && cat >> "$LOG/stdin"
[ -n "$STUB_MATRIX_STDOUT" ] && echo "$STUB_MATRIX_STDOUT"
[ -n "$STUB_MATRIX_STDERR" ] && echo "$STUB_MATRIX_STDERR" >&2
# ROCm value passed to the hook, the axis that the failure settings select on.
rocm="$4"
[[ " $STUB_INCOMPATIBLE " == *" $rocm "* ]] && { echo "unsupported pair" >&2; exit 3; }
[ "$STUB_MATRIX_ERROR" = "$rocm" ] && exit "$STUB_MATRIX_ERROR_STATUS"
exit 0
EOF
    write_stub push <<'EOF'
echo "$*" >> "$LOG/push"
[ "$STUB_READ_STDIN" = 1 ] && cat >> "$LOG/stdin"
# Failure list used for this call: the check list for a check, the push list otherwise.
failing="$STUB_PUSH_FAIL"
if [ "$1" = --check ]; then echo check >> "$LOG/events"; failing="$STUB_CHECK_FAIL"; else echo push >> "$LOG/events"; fi
# An interrupt switch fires on a push that is not a check and names the image, then stops the push as an interrupted child would.
if [ "$1" != --check ] && [ -n "$STUB_PUSH_INTERRUPT" ] && [[ "$*" == *"$STUB_PUSH_INTERRUPT"* ]]; then kill -INT "$PPID"; sleep 0.2; exit 1; fi
for value in $failing; do [[ "$*" == *"$value"* ]] && exit 1; done
exit 0
EOF
}

# Builds the release fixture by extending the generic fixture with a manifest, build stub, hook stubs and default settings.
# The function calls the base fixture, writes one llama.cpp value and two ROCm values into the manifest, then installs the stubs.
# It also exports the hook paths and clears every failure setting, so each test starts from a successful release.
# Parameters: none. Returns: status 0 after the fixture is ready and the working directory is the fixture repository.
new_fixture() {
    base_new_fixture
    write_manifest llamacpp-v0.5.0 'amd-7.14.1 amd-10.1.0' amd-gfx1200
    write_build_stub
    write_hook_stubs
    export MATRIX_SCRIPT="$FIXTURE/bin/matrix" IMAGE_PUSH_SCRIPT="$FIXTURE/bin/push"
    export STUB_DRY_FAIL= STUB_BUILD_FAIL= STUB_SHARED_TAG= STUB_NO_TAG=0 STUB_TWO_TAGS=0 STUB_READ_STDIN=0
    export STUB_INTERRUPT= STUB_TERMINATE= STUB_INCOMPATIBLE= STUB_MATRIX_ERROR= STUB_MATRIX_ERROR_STATUS=2
    export STUB_MATRIX_STDOUT= STUB_MATRIX_STDERR= STUB_CHECK_FAIL= STUB_PUSH_FAIL=
    # Empty file that the stubs append to when they read standard input, so a test can see what reached them.
    : > "$LOG/stdin"
    export STUB_SPACED_TAG=0 STUB_PUSH_INTERRUPT=
    # Path of the release entry script under test in this fixture repository.
    RELEASE="$CS/build-release-images.sh"
}

# Copies the real build-rocm.sh and the configuration files it needs into the fixture repository.
# The function brings in the real Dockerfile and the four configuration files used by the tag tests.
# It is used only by tests that need the real tag output, and it never starts a Docker build.
# Parameters: none. Returns: status 0 after the files have been copied.
use_real_build_rocm() {
    cp "$SRC/scripts/build-rocm.sh" "$REPO/scripts/"
    mkdir -p "$REPO/src/docker"
    cp "$SRC/src/docker/Dockerfile.rocm" "$REPO/src/docker/"
    cp "$SRC"/conf/{llamacpp-v0.5.0,amd-7.14.1,amd-10.1.0,amd-gfx1200,build-config}.env "$REPO/conf/"
}

# Runs the release entry script in the fixture with the given arguments and records its streams.
# The function delegates to the run helper, so stdout, stderr and the status are captured in the log directory.
# It is the normal way tests drive the release script.
# Parameters: $@ are the arguments passed to the release script. Returns: the status of the run, stored in STATUS.
release() { run "$RELEASE" "$@"; }

# Runs the release entry script with SIGINT and SIGTERM left at their default action, so signals reach it.
# The function starts the script through env so that it inherits default signal handling for the two signals.
# Tests use it to exercise interruption; the script itself is responsible for trapping those signals.
# Parameters: $@ are the arguments passed to the release script. Returns: the status of the run, stored in STATUS.
release_with_signals() { run env --default-signal=INT,TERM "$RELEASE" "$@"; }

# Lists the builds that ran for real, one line per build, as the combination words.
# The function reads the build log, keeps lines recording a real build, and prints the first three fields.
# It prints nothing when no build log exists, so callers can count zero builds.
# Parameters: none. Returns: status 0 always, with the combinations on stdout.
real_builds() { grep ' dry=0 ' "$LOG/build-rocm" 2> /dev/null | awk '{print $1, $2, $3}'; }

# Counts the real builds recorded in the fixture build log.
# The function counts the lines that real_builds prints, so a dry run contributes nothing.
# It prints a number on stdout and has no other effect.
# Parameters: none. Returns: status 0 with the count on stdout.
build_count() { real_builds | wc -l; }

# Lists the push calls that were not checks, one per line, from the push log.
# The function removes every line that starts with --check and prints what remains.
# It prints nothing when no push was recorded.
# Parameters: none. Returns: status 0 with the remaining lines on stdout.
pushes() { grep -v -- '^--check' "$LOG/push" 2> /dev/null; }

# Lists the check calls from the push log, one per line.
# The function keeps only the lines that start with --check, which are the calls made before building.
# It prints nothing when no check was recorded.
# Parameters: none. Returns: status 0 with the check lines on stdout.
checks() { grep -- '^--check' "$LOG/push" 2> /dev/null; }

# Finds the line number of the first line in the error log that contains a given text.
# The function searches the error log for the text as a fixed string and prints the number of its first match.
# It prints nothing when the text is absent, and the caller decides whether that is a failure.
# Parameters: $1 is the text to search for. Returns: status 0 with the line number on stdout.
error_line() { grep -nF -- "$1" "$LOG/err" | head -1 | cut -d: -f1; }

# Asserts that the release run started no real builds.
# The function compares the build count against zero and fails the test when a build ran.
# It records nothing and returns through the shared assertion helper.
# Parameters: none. Returns: status 0 when no build ran, otherwise the test fails.
expect_no_builds() { expect_eq "$(build_count)" 0; }
