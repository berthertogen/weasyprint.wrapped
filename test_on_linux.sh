#!/bin/bash
# Prints a PDF with the built Linux asset in a clean container that has only
# fontconfig and fonts-dejavu-core installed. Exits non-zero on any failure.
#
# Usage: ./test_on_linux.sh [path/to/standalone-linux-64.zip]
set -euo pipefail

# Not pinned, unlike the build image: this stands in for a consumer's up-to-date machine.
IMAGE="ubuntu:22.04"
ZIP="${1:-assets/standalone-linux-64.zip}"

if [ ! -f "$ZIP" ]; then
    echo "❌ Error: '$ZIP' does not exist. Build it with ./build-on-linux.sh."
    exit 1
fi

WORK_DIR="$(mktemp -d)"
trap 'rm -rf "$WORK_DIR"' EXIT
BUNDLE_DIR="$WORK_DIR/weasyprint-linux"

echo ">>> Extract $ZIP..."
unzip -q "$ZIP" -d "$WORK_DIR"

if [ ! -f "$BUNDLE_DIR/weasyprint" ]; then
    echo "❌ Error: '$ZIP' does not contain weasyprint-linux/weasyprint."
    exit 1
fi
chmod +x "$BUNDLE_DIR/weasyprint"

echo ">>> Print in a clean $IMAGE container..."
if ! docker run --rm \
    -v "$BUNDLE_DIR":/weasyprint:ro \
    -e DEBIAN_FRONTEND=noninteractive \
    "$IMAGE" \
    bash -c '
    set -e

    # Keep this list minimal: anything added here hides what the asset really needs.
    apt-get update -qq
    apt-get install -y -qq --no-install-recommends fontconfig fonts-dejavu-core > /dev/null

    echo "<!DOCTYPE html><title>Test</title><h1>Test</h1><p>Printed in a clean container.</p>" > /tmp/input.html
    /weasyprint/weasyprint /tmp/input.html /tmp/output.pdf

    if [ ! -s /tmp/output.pdf ]; then
        echo "The CLI succeeded, but wrote no PDF."
        exit 1
    fi
    if [ "$(head -c 5 /tmp/output.pdf)" != "%PDF-" ] || ! tail -c 32 /tmp/output.pdf | grep -aq "%%EOF"; then
        echo "The CLI succeeded, but its output is not a complete PDF."
        exit 1
    fi
    echo "PDF size: $(stat -c %s /tmp/output.pdf) bytes"
    '; then
    echo "❌ Error: the clean container test failed, see the output above."
    exit 1
fi

echo "✅ Success: a complete PDF was printed."
