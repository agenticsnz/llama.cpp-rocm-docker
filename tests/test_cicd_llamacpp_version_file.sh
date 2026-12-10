#!/usr/bin/env bash
# Tests for .cicd/scripts/llamacpp-version-file.sh: previous version, port reading and the version file template.
source "$(dirname "${BASH_SOURCE[0]}")/cicd_test_lib.sh"

lib() { source "$CS/llamacpp-version-file.sh" || exit 1; }
conf_with() { printf 'LLAMA_ARG_PORT=%s\n' "$2" > "$REPO/conf/llamacpp-$1.env"; }
previous() { basename "$(find_previous_version "$REPO/conf" "$1")"; }

# Tests that the nearest lower version file is chosen when a higher one also exists.
# Expected outcome: find_previous_version names the v0.5.0 file for v0.6.0.
# Gherkin:
#   Scenario: The nearest lower version is chosen
#     Given version files v0.5.0 and v1.1.1
#     When find_previous_version runs for v0.6.0
#     Then it prints the v0.5.0 file
test_nearest_lower() { lib; conf_with v1.1.1 9000; expect_eq "$(previous v0.6.0)" llamacpp-v0.5.0.env; }

# Tests that versions are compared as numbers, so v0.10.0 is above v0.9.0.
# Expected outcome: find_previous_version names the v0.10.0 file for v0.11.0.
# Gherkin:
#   Scenario: Version order is numeric
#     Given version files v0.9.0 and v0.10.0
#     When find_previous_version runs for v0.11.0
#     Then it prints the v0.10.0 file
test_numeric_order() { lib; conf_with v0.9.0 1; conf_with v0.10.0 2; expect_eq "$(previous v0.11.0)" llamacpp-v0.10.0.env; }

# Tests that no previous version is found when conf/ holds no llama.cpp version file.
# Expected outcome: find_previous_version fails for v0.6.0.
# Gherkin:
#   Scenario: No version files gives no previous version
#     Given conf/ holds no llamacpp file
#     When find_previous_version runs for v0.6.0
#     Then it fails
test_no_version_files() { lib; rm "$REPO"/conf/llamacpp-*.env; ! find_previous_version "$REPO/conf" v0.6.0 || fail found; }

# Tests that the port value is read from a file that sets LLAMA_ARG_PORT.
# Expected outcome: read_port prints 8080.
# Gherkin:
#   Scenario: The port is read
#     Given a file with LLAMA_ARG_PORT=8080
#     When read_port reads it
#     Then it prints 8080
test_port_read() { lib; conf_with v0.1.0 8080; expect_eq "$(read_port "$REPO/conf/llamacpp-v0.1.0.env")" 8080; }

# Tests that a file with no LLAMA_ARG_PORT line gives no port.
# Expected outcome: read_port fails.
# Gherkin:
#   Scenario: A file without a port gives none
#     Given a file with no LLAMA_ARG_PORT line
#     When read_port reads it
#     Then it fails
test_port_absent() { lib; echo X=1 > "$LOG/f"; ! read_port "$LOG/f" || fail read; }

# Tests that a port line ending in CRLF gives a port with no carriage return.
# Expected outcome: read_port prints 8080 with no trailing CR.
# Gherkin:
#   Scenario: A CRLF file gives a clean port
#     Given a file with the line LLAMA_ARG_PORT=8080 ending in CRLF
#     When read_port reads it
#     Then it prints 8080 with no carriage return
test_port_crlf() { lib; printf 'LLAMA_ARG_PORT=8080\r\n' > "$LOG/f"; expect_eq "$(read_port "$LOG/f")" 8080; }

# Tests that the rendered version file equals the template in the spec for v0.6.0, issue 123, date 2026-12-09, port 8080, commit d8123504, tag b11429.
# Expected outcome: the rendered output matches the template exactly.
# Gherkin:
#   Scenario: The version file matches the template
#     Given upstream v0.6.0 is commit d8123504 with tag b11429
#     And the UTC date is 2026-12-09
#     And conf/llamacpp-v0.5.0.env sets LLAMA_ARG_PORT=8080
#     When add-llamacpp-version.sh v0.6.0 123 runs
#     Then conf/llamacpp-v0.6.0.env equals the template above
test_rendered_template() {
    lib
    render_version_file v0.6.0 123 2026-12-09 8080 d81235049384534c167caea52b85a694f6103d14 b11429 > "$LOG/rendered"
    diff -u - "$LOG/rendered" <<'EOF' || fail differs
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
EOF
}

run_tests "$@"
