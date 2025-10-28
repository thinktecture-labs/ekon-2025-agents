#!/bin/bash

# Build script for PascalAgent
# Requires Free Pascal Compiler (fpc) to be installed

echo "Building PascalAgent..."
echo ""

# Check if fpc is installed
if ! command -v fpc &> /dev/null; then
    echo "Error: Free Pascal Compiler (fpc) not found"
    echo "Please install FPC from https://www.freepascal.org/"
    exit 1
fi

echo "FPC version:"
fpc -iV
echo ""

# Check for OpenSSL 3.x compatibility (macOS with Homebrew)
if [[ "$OSTYPE" == "darwin"* ]] && [ -d "/opt/homebrew/opt/openssl@3/lib" ]; then
    OPENSSL_LIB="/opt/homebrew/opt/openssl@3/lib"

    # Check if we need to create OpenSSL 1.1 compatibility symlinks
    if [ ! -e "$OPENSSL_LIB/libssl.1.1.dylib" ]; then
        echo "Setting up OpenSSL 3.x compatibility for FPC..."
        cd "$OPENSSL_LIB"
        ln -sf libssl.3.dylib libssl.1.1.dylib 2>/dev/null
        ln -sf libcrypto.3.dylib libcrypto.1.1.dylib 2>/dev/null
        cd - > /dev/null

        if [ -e "$OPENSSL_LIB/libssl.1.1.dylib" ]; then
            echo "✓ OpenSSL compatibility symlinks created"
        else
            echo "⚠ Warning: Could not create OpenSSL symlinks (permission denied?)"
            echo "  HTTPS support may not work. See SSL_FIX.md for manual setup."
        fi
        echo ""
    fi
fi

# Create output directory
mkdir -p bin

# Compile the program
echo "Compiling PascalAgent..."
fpc -MObjFPC \
    -Scghi \
    -O2 \
    -g \
    -gl \
    -l \
    -vewnhibq \
    -Fi./src \
    -Fu./src/Core \
    -Fu./src/LLM \
    -Fu./src/Tools \
    -Fu./src/Memory \
    -Fu./src/UI \
    -Fu./src/Utilities \
    -FE./bin \
    -FU./lib \
    PascalAgent.lpr

if [ $? -eq 0 ]; then
    echo ""
    echo "Build successful!"
    echo "Executable: bin/PascalAgent"
    echo ""
    echo "To run the agent:"
    echo "  cd bin"
    echo "  ./PascalAgent [path/to/appsettings.json]"
else
    echo ""
    echo "Build failed!"
    exit 1
fi
