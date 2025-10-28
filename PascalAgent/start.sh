#!/bin/bash
# PascalAgent startup script with automatic OpenSSL detection
# Works on any macOS system with Homebrew

set -e

# Function to find OpenSSL installation
find_openssl() {
    # Try to find Homebrew's OpenSSL
    if command -v brew &> /dev/null; then
        local OPENSSL_PREFIX=$(brew --prefix openssl@3 2>/dev/null || brew --prefix openssl 2>/dev/null || echo "")
        if [ -n "$OPENSSL_PREFIX" ] && [ -d "$OPENSSL_PREFIX/lib" ]; then
            echo "$OPENSSL_PREFIX/lib"
            return 0
        fi
    fi

    # Check common Homebrew locations
    for PREFIX in /opt/homebrew /usr/local; do
        for VERSION in openssl@3 openssl@3.3 openssl@3.4 openssl@3.5 openssl@3.6 openssl; do
            if [ -d "$PREFIX/opt/$VERSION/lib" ]; then
                echo "$PREFIX/opt/$VERSION/lib"
                return 0
            fi
        done
    done

    # Not found
    return 1
}

# Detect OpenSSL library path
OPENSSL_LIB=$(find_openssl)
if [ -z "$OPENSSL_LIB" ]; then
    echo "Warning: Could not find Homebrew OpenSSL installation"
    echo "HTTPS endpoints may not work. For HTTPS support:"
    echo "  brew install openssl@3"
    echo ""
else
    export DYLD_FALLBACK_LIBRARY_PATH="$OPENSSL_LIB:$DYLD_FALLBACK_LIBRARY_PATH"
fi

# Get script directory
SCRIPT_DIR="$(cd "$(dirname "$0")" && pwd)"

# Check if binary exists
if [ ! -f "$SCRIPT_DIR/bin/PascalAgent" ]; then
    echo "Error: PascalAgent binary not found. Please run ./build.sh first"
    exit 1
fi

# Default config if not specified
if [ -z "$1" ]; then
    CONFIG="$SCRIPT_DIR/appsettings.json"
else
    CONFIG="$1"
fi

# Convert relative paths to absolute
if [[ "$CONFIG" != /* ]]; then
    CONFIG="$SCRIPT_DIR/$CONFIG"
fi

# Check if config exists
if [ ! -f "$CONFIG" ]; then
    echo "Error: Configuration file not found: $CONFIG"
    echo ""
    echo "Usage: $0 [config-file]"
    echo ""
    echo "Available configs:"
    ls -1 "$SCRIPT_DIR"/appsettings*.json 2>/dev/null | xargs -n1 basename
    exit 1
fi

# Run PascalAgent from parent directory so it accesses data/ and Prompts/ correctly
cd "$SCRIPT_DIR"
exec ./bin/PascalAgent "$CONFIG"
