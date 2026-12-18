# shellcheck shell=bash disable=SC2034
# Shared by the build scripts of the engine (engine/build), the ports
# (ports/build) and CI (.github). Sourced, not executed; the variables it sets
# are used by the scripts that source it.
set -euo pipefail

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/../.." && pwd)"
JOBS="${JOBS:-$(nproc)}"

# The console: the R36S and other RK3326 handhelds (4x Cortex-A35) running
# ArkOS, whose 32-bit (armhf) userland and libMali drive KMSDRM.
ARCH=armhf
TRIPLET=arm-linux-gnueabihf
CPU_FLAGS="-mcpu=cortex-a35 -mfpu=neon-fp-armv8 -mfloat-abi=hard"
CMAKE_PROCESSOR=arm
MESON_CPU_FAMILY=arm
OPENSSL_TARGET=linux-armv4
# NEON is always present on Cortex-A35; upstream disables it for generic ARMv7.
OPENAL_FLAGS="-DALSOFT_CPUEXT_NEON=ON"

WORK="$ROOT/.work"                      # everything here is recreated by make
EWORK="$WORK/engine"                    # the engine's build
SRC="$EWORK/src"                        # pinned sources
DEPS="$EWORK/deps"                      # mkxp-z copy whose linux/Makefile builds the libraries
DOWNLOADS="$DEPS/linux/downloads/$ARCH"
PREFIX="$DEPS/linux/build-$ARCH"        # installed libraries
ENGINE_SRC="$EWORK/mkxp-z"              # mkxp-z copy with every engine patch applied
ENGINE_OUT="$EWORK/out"                 # the engine folder every package contains

log()  { printf '\n\033[1;36m==> %s\033[0m\n' "$*"; }
note() { printf '    %s\n' "$*"; }
die()  { printf '\033[1;31merror:\033[0m %s\n' "$*" >&2; exit 1; }

# Lines of engine/sources.lock of one kind, comments stripped.
lock_entries() {
    sed -e 's/#.*//' "$ROOT/engine/sources.lock" | awk -v kind="$1" '$1 == kind'
}

# Hash of files and directories (paths relative to the checkout), used to
# decide whether a cached step is stale. Same result in and out of Docker.
inputs_hash() {
    (cd "$ROOT" && find "$@" -type f -print0 | sort -z | xargs -0 sha256sum | sha256sum | cut -c1-16)
}

# Everything the libraries' build depends on (also the CI cache key).
deps_inputs() {
    echo "engine/sources.lock engine/build/deps.sh engine/build/lib.sh" \
         "engine/build/Dockerfile engine/patches/sdl2 $(cd "$ROOT" && echo engine/patches/mkxp-z/0001-*)"
}

# Copy a pinned source (with its .git, some builds read it) and apply patches.
stage_source() {
    local name="$1" dest="$2"; shift 2
    [[ -d $SRC/$name ]] || die "source '$name' missing; run engine/build/fetch.sh"
    rm -rf "$dest"
    mkdir -p "$(dirname "$dest")"
    cp -a "$SRC/$name" "$dest"
    # Outside a repository of its own, git apply would patch relative to the
    # enclosing checkout (this one) and skip every file. The engine's source
    # bundle (engine-<version>-sources.tar.gz) carries no .git.
    [[ $# -eq 0 || -e $dest/.git ]] || git init -q "$dest"
    local patch
    for patch in "$@"; do
        git -C "$dest" apply --whitespace=nowarn "$patch" || die "patch does not apply: ${patch#"$ROOT"/}"
        note "patched: ${patch#"$ROOT"/}"
    done
}
