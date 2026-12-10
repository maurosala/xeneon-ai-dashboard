#!/usr/bin/env bash
# Usato dalla CI: stampa la toolchain e fallisce se l'SDK macOS e' piu' vecchio di quello richiesto da Package.swift.
set -euo pipefail

REQUIRED_SDK_MAJOR=27

xcodebuild -version
swift --version
sdk="$(xcrun --sdk macosx --show-sdk-version)"
echo "SDK macOS: $sdk"
if [ "${sdk%%.*}" -lt "$REQUIRED_SDK_MAJOR" ]; then
    echo "::error::macOS SDK $REQUIRED_SDK_MAJOR or later is required (found Xcode with SDK $sdk). Update runs-on (xcode-27 image or later) or the Xcode version."
    exit 1
fi
