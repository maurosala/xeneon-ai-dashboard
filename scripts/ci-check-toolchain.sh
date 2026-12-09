#!/usr/bin/env bash
# Usato dalla CI: stampa la toolchain e fallisce se l'SDK macOS e' piu' vecchio di quello richiesto da Package.swift.
set -euo pipefail

REQUIRED_SDK_MAJOR=27

xcodebuild -version
swift --version
sdk="$(xcrun --sdk macosx --show-sdk-version)"
echo "SDK macOS: $sdk"
if [ "${sdk%%.*}" -lt "$REQUIRED_SDK_MAJOR" ]; then
    echo "::error::Serve l'SDK macOS $REQUIRED_SDK_MAJOR o successivo (Xcode trovato con SDK $sdk). Aggiorna runs-on (immagine xcode-27 o successiva) o la versione di Xcode."
    exit 1
fi
