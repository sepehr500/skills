#!/bin/bash
# LaTeX to PDF compiler using tectonic
# Downloads tectonic automatically if not available

set -e

TECTONIC_VERSION="0.15.0"
TECTONIC_BIN="/tmp/tectonic"

# Check for input file
if [ -z "$1" ]; then
    echo "Usage: $0 <input.tex> [output-dir]"
    exit 1
fi

INPUT_FILE="$1"
OUTPUT_DIR="${2:-$(dirname "$INPUT_FILE")}"

if [ ! -f "$INPUT_FILE" ]; then
    echo "Error: Input file not found: $INPUT_FILE"
    exit 1
fi

# Function to download tectonic
download_tectonic() {
    echo "Downloading tectonic ${TECTONIC_VERSION}..."

    # Detect architecture
    ARCH=$(uname -m)
    case "$ARCH" in
        x86_64)  ARCH_NAME="x86_64-unknown-linux-gnu" ;;
        aarch64) ARCH_NAME="aarch64-unknown-linux-gnu" ;;
        arm64)   ARCH_NAME="aarch64-apple-darwin" ;;
        *)
            # Try macOS x86_64
            if [ "$(uname)" = "Darwin" ]; then
                ARCH_NAME="x86_64-apple-darwin"
            else
                echo "Error: Unsupported architecture: $ARCH"
                exit 1
            fi
            ;;
    esac

    URL="https://github.com/tectonic-typesetting/tectonic/releases/download/tectonic%40${TECTONIC_VERSION}/tectonic-${TECTONIC_VERSION}-${ARCH_NAME}.tar.gz"

    curl -sL "$URL" | tar xz -C /tmp
    chmod +x "$TECTONIC_BIN"

    if [ ! -x "$TECTONIC_BIN" ]; then
        echo "Error: Failed to download tectonic"
        exit 1
    fi

    echo "Tectonic installed to $TECTONIC_BIN"
}

# Check if tectonic is available
if [ -x "$TECTONIC_BIN" ]; then
    TECTONIC="$TECTONIC_BIN"
elif command -v tectonic &> /dev/null; then
    TECTONIC="tectonic"
else
    download_tectonic
    TECTONIC="$TECTONIC_BIN"
fi

# Get the base name for output
BASENAME=$(basename "$INPUT_FILE" .tex)
OUTPUT_PDF="${OUTPUT_DIR}/${BASENAME}.pdf"

echo "Compiling: $INPUT_FILE"
echo "Output: $OUTPUT_PDF"

# Compile with tectonic
cd "$(dirname "$INPUT_FILE")"
"$TECTONIC" "$(basename "$INPUT_FILE")" 2>&1

# Verify output
if [ -f "$OUTPUT_PDF" ]; then
    SIZE=$(ls -lh "$OUTPUT_PDF" | awk '{print $5}')
    echo ""
    echo "Success! PDF created: $OUTPUT_PDF ($SIZE)"
else
    echo "Error: PDF was not created"
    exit 1
fi
