#!/bin/sh
set -eu

# Generate an input to ProcessInfoPlistFile. Never edit the product after processing or signing.
version=${CURRENT_PROJECT_VERSION:-}
if [ -z "$version" ]; then
    if [ "$(/usr/bin/git -C "$SRCROOT" rev-parse --is-shallow-repository 2>/dev/null || true)" != false ]; then
        echo "error: Set CURRENT_PROJECT_VERSION to a positive build number or use a full Git checkout." >&2
        exit 1
    fi
    version=$(/usr/bin/git -C "$SRCROOT" rev-list --count HEAD)
fi
case "$version" in
    ''|0*|*[!0-9]*) echo "error: Invalid build number '$version'. Expected a positive integer." >&2; exit 1 ;;
esac

# Check HEAD on every build, including branch switches and packed refs.
# Keep the input timestamp stable when neither the template nor the number changed.
output=$SCRIPT_OUTPUT_FILE_0
tmp=$(mktemp "$output.XXXXXX")
trap 'rm -f "$tmp"' EXIT
/usr/bin/plutil -replace CFBundleVersion -string "$version" -o "$tmp" "$SCRIPT_INPUT_FILE_0"
if ! cmp -s "$tmp" "$output"; then
    mv -f "$tmp" "$output"
fi
