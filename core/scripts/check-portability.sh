#!/bin/bash
# Builds the core for macOS and for Linux, so a change that reaches for an Apple-only API is
# caught before it reaches a desktop build.
set -e

cd "$(dirname "${BASH_SOURCE[0]}")/.."

SDK_ID="swift-6.2-RELEASE_static-linux-0.0.1"
SDK_BUNDLE="$HOME/Library/org.swift.swiftpm/swift-sdks/${SDK_ID}.artifactbundle"
TOOLCHAIN="${SWIFT_6_2_TOOLCHAIN:-}"
if [ -z "$TOOLCHAIN" ]; then
    for candidate in \
        "/Library/Developer/Toolchains/swift-6.2-RELEASE.xctoolchain/usr/bin/swift" \
        "$HOME/Library/Developer/Toolchains/swift-6.2-RELEASE.xctoolchain/usr/bin/swift" \
        "$(command -v swift-6.2 2>/dev/null || true)"
    do
        if [ -n "$candidate" ] && [ -x "$candidate" ]; then
            TOOLCHAIN="$candidate"
            break
        fi
    done
fi

echo "==> macOS build and tests"
swift build
swift test

if [ -d "$SDK_BUNDLE" ] && [ -x "$TOOLCHAIN" ]; then
    echo "==> Linux x86_64 build"
    "$TOOLCHAIN" build --swift-sdk "$SDK_ID"
    echo "PASS: the core builds for macOS and Linux x86_64"
else
    echo "SKIP: the Linux SDK is not installed."
    echo "  SDK:    $SDK_BUNDLE"
    echo "  Swift:  $TOOLCHAIN"
    echo "  The static SDK comes from https://www.swift.org/download/ and needs the matching toolchain."
fi
