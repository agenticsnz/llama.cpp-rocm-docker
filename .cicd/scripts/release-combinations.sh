# Reads the manifest values of each axis, applies pins and forms the combinations to build. Sourced, not run.

# Prints the manifest values of one axis, or only the pin when the pin is one of them.
# The function asks the manifest tool for the axis, fails when that fails or the axis is empty, and checks a pin as a whole line.
# A pin is matched with grep as a whole line, so a part of a value such as amd-10.1 never counts as a listed value.
# Parameters: $1 is the manifest axis key (llama-cpp, amd-rocm or amd-arch); $2 is the pin value, or an empty string for no pin.
# Returns: status 0 with the values or the pin on standard output; status 1 with a message on standard error when the manifest cannot be read, the axis is empty or the pin is not listed.
list_axis_values() {
    # Manifest axis key being read, passed through to the manifest tool.
    local axis="$1"
    # Pin the caller asked for, or empty when every value is wanted.
    local pin="$2"
    # Values the manifest lists for this axis, one per line.
    local values
    if ! values="$(scripts/release_manifest_tool.sh --list "$axis" < /dev/null)"; then
        echo "Cannot read the $axis values from the manifest." >&2
        return 1
    fi
    if [ -z "$values" ]; then
        echo "The manifest lists no $axis values." >&2
        return 1
    fi
    if [ -z "$pin" ]; then
        printf '%s\n' "$values"
        return 0
    fi
    if grep -qxF -- "$pin" <<< "$values"; then
        echo "$pin"
        return 0
    fi
    echo "Pinned value $pin is not listed for $axis in the manifest." >&2
    return 1
}

# Prints one combination per line for every llama.cpp, ROCm and architecture value, in that nesting order.
# The function splits each axis into an array without empty entries, forms every llama.cpp and ROCm pair, then appends each architecture to every pair.
# Each combination is printed as the three values separated by single spaces, so an empty axis yields no output at all.
# Parameters: $1 is the llama.cpp values, $2 the ROCm values and $3 the architecture values, each one value per line.
# Returns: status 0 with the combinations on standard output.
list_combinations() {
    # Llama.cpp values with empty lines dropped, one array element per value.
    local -a llamacpp_values=()
    # ROCm values with empty lines dropped, one array element per value.
    local -a rocm_values=()
    # Architecture values with empty lines dropped, one array element per value.
    local -a arch_values=()
    # Llama.cpp and ROCm pairs, each written as two values separated by a space.
    local -a pair_values=()
    # Loop variables for the llama.cpp, ROCm, pair and architecture values in turn.
    local llamacpp rocm pair arch
    mapfile -t llamacpp_values < <(printf '%s\n' "$1" | grep -v '^$' || true)
    mapfile -t rocm_values < <(printf '%s\n' "$2" | grep -v '^$' || true)
    mapfile -t arch_values < <(printf '%s\n' "$3" | grep -v '^$' || true)
    for llamacpp in "${llamacpp_values[@]}"; do
        for rocm in "${rocm_values[@]}"; do
            pair_values+=("$llamacpp $rocm")
        done
    done
    for pair in "${pair_values[@]}"; do
        for arch in "${arch_values[@]}"; do
            printf '%s %s\n' "$pair" "$arch"
        done
    done
}
