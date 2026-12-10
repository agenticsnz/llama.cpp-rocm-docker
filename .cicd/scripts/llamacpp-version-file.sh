# Previous version, port and version file contents for a llama.cpp release. Sourced, not run.

# Prints the path of the llamacpp version file with the highest version below the given tag.
# The function lists the llamacpp-vX.Y.Z.env files, adds the tag to that list, sorts the versions with sort -V so numbers compare as numbers, and prints the entry just before the tag.
# It fails when no version below the tag exists, so a release is never given a port from a newer release.
# Parameters: $1 is the conf directory, $2 is the release tag such as v0.6.0.
# Prints: the path of the nearest lower version file on one line.
# Returns: status 0 with the path on standard output, status 1 when no lower version file exists.
find_previous_version() {
    # The version numbers, such as v0.5.0, of every existing llama.cpp version file.
    local listing=""
    listing="$(for version_file in "$1"/llamacpp-v*.env; do
        [ -e "$version_file" ] && basename "$version_file" .env | sed 's/^llamacpp-//'
    done)"
    # The nearest lower version, empty when the tag sorts first.
    local previous_version=""
    previous_version="$(printf '%s\n' "$listing" "$2" | sed '/^$/d' | sort -V \
        | awk -v tag="$2" '$0 == tag { print previous; exit } { previous = $0 }')"
    [ -n "$previous_version" ] || return 1
    printf '%s\n' "$1/llamacpp-$previous_version.env"
}

# Prints the LLAMA_ARG_PORT value from a version file, without any carriage return.
# The function removes carriage returns first, so a CRLF file gives the same port as an LF file, then prints the value of the LLAMA_ARG_PORT line.
# It fails when the file has no such line, so a port is never invented.
# Parameters: $1 is the path of the version file to read.
# Prints: the port number on one line.
# Returns: status 0 with the port on standard output, status 1 when no LLAMA_ARG_PORT line exists.
read_port() {
    # The port value found on the LLAMA_ARG_PORT line, empty when there is none.
    local port_value=""
    port_value="$(tr -d '\r' < "$1" | sed -n 's/^LLAMA_ARG_PORT=//p' | head -n 1)"
    [ -n "$port_value" ] || return 1
    printf '%s\n' "$port_value"
}

# Prints the text of a new llama.cpp version file, filled in from the given values.
# The function writes the template from the CI/CD design, with the tag, issue, date, port and build tag substituted, and the first eight characters of the commit SHA in the comment.
# It performs no file access, and the caller writes the output to conf/llamacpp-<tag>.env.
# Parameters: $1 is the release tag, $2 the issue number, $3 the UTC date as YYYY-MM-DD, $4 the port, $5 the full commit SHA, $6 the bNNNN build tag.
# Prints: the complete version file on standard output.
render_version_file() {
    # The first eight characters of the commit SHA, as the template quotes them.
    local short_sha="${5:0:8}"
    cat <<EOF
# llama.cpp version axis: tag $1.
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
# Created: $3
# Backing issue: #$2

LLAMA_CPP_VERSION=$1

# The port this image serves on. llama-server reads LLAMA_ARG_PORT as its
# --port. build-rocm.sh passes this value to the build as --build-arg.
LLAMA_ARG_PORT=$4

# The bNNNN build tag on this release's commit ($1 is commit $short_sha,
# tagged $6). The web UI bundle is fetched by this tag; a shallow clone has
# no commit count to derive it from. build-rocm.sh passes this value to the
# build as --build-arg.
HF_UI_VERSION=$6
EOF
}
