#!/usr/bin/env bash
# Cross-target for R36S / ArkOS, using the armhf toolchain.
set -euo pipefail

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
TARGET_CONFIG="$ROOT/config/targets/armv7old.env"

if [[ ! -f "$TARGET_CONFIG" ]]; then
    echo "FATAL: missing target config: $TARGET_CONFIG" >&2
    exit 1
fi

# shellcheck disable=SC1090
source "$TARGET_CONFIG"

export ARCH="$MKXPZ_TARGET"
export ARCH_OPENSSL=linux-armv4
export ARCH_CFLAGS="$MKXPZ_CPU_FLAGS"
export ARCH_CONFIGURE=arm-linux-gnueabihf
export CC="$ARCH_CONFIGURE-gcc"
export ARCH_CMAKE_TOOLCHAIN=toolchain-arm32.cmake
export ARCH_MESON_TOOLCHAIN=meson-armv7old.txt
