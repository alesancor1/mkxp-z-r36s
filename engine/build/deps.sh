#!/usr/bin/env bash
# Cross-build every library mkxp-z links against, using mkxp-z's own
# linux/Makefile (patched by engine/patches/mkxp-z/0001). Libraries are built one
# group at a time: the Makefile's configure steps don't depend on the
# libraries they probe for, so a parallel make races (e.g. vorbis before ogg).
#
# Usage: engine/build/deps.sh
# shellcheck source=engine/build/lib.sh
source "$(dirname "${BASH_SOURCE[0]}")/lib.sh"

# shellcheck disable=SC2046
INPUTS=$(inputs_hash $(deps_inputs))
if [[ -f $DEPS/.complete && $(cat "$DEPS/.complete") == "$INPUTS" ]]; then
    log "Dependencies are up to date"
    exit 0
fi
# Same inputs but unfinished: resume (the Makefile skips finished libraries).
if [[ ! -f $DEPS/.inputs || $(cat "$DEPS/.inputs") != "$INPUTS" ]]; then
    log "Preparing dependency tree"
    stage_source mkxp-z "$DEPS" "$ROOT/engine/patches/mkxp-z/0001-"*.patch
    echo "$INPUTS" > "$DEPS/.inputs"
fi
mkdir -p "$DOWNLOADS" "$PREFIX/lib/pkgconfig" "$PREFIX/include"

# The Makefile clones whatever is missing; pre-staging pinned copies stops it.
for name in ogg vorbis theora libpng pixman physfs sdl2_image sdl_sound sdl2_ttf \
            freetype openal fluidsynth openssl uchardet ruby zlib bzip2; do
    [[ -d $DOWNLOADS/$name ]] || stage_source "$name" "$DOWNLOADS/$name"
done
[[ -d $DOWNLOADS/sdl2 ]] || stage_source sdl2 "$DOWNLOADS/sdl2" "$ROOT/engine/patches/sdl2/"*.patch
# The pixman tarball ships a generated configure but no autogen.sh.
[[ -x $DOWNLOADS/pixman/autogen.sh ]] || printf '#!/bin/sh\nexec ./configure "$@"\n' > "$DOWNLOADS/pixman/autogen.sh"
chmod +x "$DOWNLOADS/pixman/autogen.sh"
# Ruby would download its bundled gems from rubygems.org during the build;
# none of them (rake, minitest, ...) is needed to run game scripts.
echo '# emptied by engine/build/deps.sh' > "$DOWNLOADS/ruby/gems/bundled_gems"
# A Ruby git checkout lacks config.guess and config.sub, and its configure
# would download them; automake's copies do.
for f in config.guess config.sub; do
    [[ -f $DOWNLOADS/ruby/tool/$f ]] || cp "$(automake --print-libdir)/$f" "$DOWNLOADS/ruby/tool/"
done

# Toolchain file for the console, used by the Makefile's cmake steps.
cat > "$DEPS/linux/toolchain-target.cmake" <<EOF
set(CMAKE_SYSTEM_NAME Linux)
set(CMAKE_SYSTEM_PROCESSOR $CMAKE_PROCESSOR)
set(CMAKE_C_COMPILER $TRIPLET-gcc)
set(CMAKE_CXX_COMPILER $TRIPLET-g++)
set(CMAKE_FIND_ROOT_PATH_MODE_PROGRAM NEVER)
set(CMAKE_FIND_ROOT_PATH_MODE_LIBRARY ONLY)
set(CMAKE_FIND_ROOT_PATH_MODE_INCLUDE ONLY)
set(CMAKE_FIND_ROOT_PATH_MODE_PACKAGE ONLY)
EOF

export ARCH ARCH_CONFIGURE="$TRIPLET" ARCH_OPENSSL="$OPENSSL_TARGET"
export ARCH_CFLAGS="$CPU_FLAGS" ARCH_CMAKE_TOOLCHAIN=toolchain-target.cmake
export CC="$TRIPLET-gcc" OPENAL_FLAGS
# The Makefile hands its CFLAGS to cmake as C flags only; C++ libraries
# (OpenAL, uchardet) pick up the CPU flags from here. CPPFLAGS lets
# preprocessor-only steps (libpng's pnglibconf.h) see our zlib.
export CXXFLAGS="-O3 $CPU_FLAGS" CPPFLAGS="-I$PREFIX/include"
# The Makefile places everything under ${PWD}, which make -C does not update.
mk() { ( cd "$DEPS/linux" && make -j"$JOBS" "$@" ); }
quiet() { local log="$EWORK/logs/$1.log"; shift; mkdir -p "$EWORK/logs"
          "$@" > "$log" 2>&1 || { tail -40 "$log"; die "failed, full log: ${log#"$ROOT"/}"; }; }

log "zlib and bzip2 (no rule upstream: it expects them from the distro)"
if [[ ! -f $PREFIX/lib/libz.a ]]; then
    quiet zlib bash -c "cd '$DOWNLOADS/zlib' && CHOST=$TRIPLET CFLAGS='-O3 $CPU_FLAGS' ./configure --prefix='$PREFIX' --static && make -j$JOBS && make install"
fi
if [[ ! -f $PREFIX/lib/libbz2.a ]]; then
    quiet bzip2 make -C "$DOWNLOADS/bzip2" -j"$JOBS" libbz2.a CC="$CC" AR="$TRIPLET-ar" RANLIB="$TRIPLET-ranlib" \
        CFLAGS="-O2 -D_FILE_OFFSET_BITS=64 $CPU_FLAGS"
    cp "$DOWNLOADS/bzip2/libbz2.a" "$PREFIX/lib/"; cp "$DOWNLOADS/bzip2/bzlib.h" "$PREFIX/include/"
fi

log "Target sysroot: DRM/GBM/EGL/ALSA headers and pkg-config files"
# SDL builds its KMSDRM video and ALSA audio drivers only if it finds these;
# both are built to dlopen() the console's own libraries at runtime.
SYSROOT="$SRC/sysroot-$ARCH/usr"
[[ -d $SYSROOT ]] || die "no sysroot-$ARCH in engine/sources.lock"
for pc in libdrm gbm egl alsa; do
    sed "s|^prefix=.*|prefix=$SYSROOT|" "$SYSROOT/lib/$TRIPLET/pkgconfig/$pc.pc" > "$PREFIX/lib/pkgconfig/$pc.pc"
done
# OpenAL finds ALSA through CMake's FindALSA, which searches the prefix.
cp -a "$SYSROOT/include/alsa" "$PREFIX/include/"
cp -a "$SYSROOT/lib/$TRIPLET/"libasound.so* "$PREFIX/lib/"

log "Libraries"
# FreeType commits its top-level configure, so the Makefile never runs
# autogen.sh, which generates builds/unix/configure.
if [[ ! -f $DOWNLOADS/freetype/builds/unix/configure ]]; then
    quiet freetype-autogen bash -c "cd '$DOWNLOADS/freetype' && ./autogen.sh"
fi
for step in libogg libvorbis libtheora libpng pixman physfs sdl2 sdl2image sdlsound \
            freetype sdl2ttf openal openssl fluidsynth uchardet; do
    note "$step"
    flags=()
    # theora's configure adds -Werror=uninitialized, and gcc 9 at -O3 for ARM
    # then rejects a false positive in its IDCT.
    [[ $step == libtheora ]] && flags=("ARCH_CFLAGS=$CPU_FLAGS -Wno-error=maybe-uninitialized")
    quiet "$step" mk "$step" "${flags[@]}"
done
# Fail now rather than ship an engine with no video or no sound.
ar t "$PREFIX/lib/libSDL2.a" | grep -qi kmsdrm || die "SDL2 was built without KMSDRM video"
ar t "$PREFIX/lib/libSDL2.a" | grep -qi alsa   || die "SDL2 was built without ALSA audio"
ar t "$PREFIX/lib/libopenal.a" | grep -qi alsa || die "OpenAL was built without its ALSA backend"
note "verified: SDL2 has KMSDRM + ALSA, OpenAL has ALSA"

log "Ruby 3.1 (slowest step)"
# --disable-rpath: otherwise ruby-3.1.pc adds this build's library folder to
# the engine's RUNPATH.
RUBY_FLAGS="--with-baseruby=$(command -v ruby) --disable-rpath"
export RUBY_FLAGS
quiet ruby mk ruby
# Upstream quirk (see linux/vars.sh): make install DESTDIR=prefix installs
# into prefix/prefix. Flatten it once.
if [[ -d $PREFIX$PREFIX ]]; then
    cp -a "$PREFIX$PREFIX/." "$PREFIX/"
    nested_top="${PREFIX#/}"
    rm -rf "${PREFIX:?}/${nested_top%%/*}"
fi
# libruby must stay shared: the standard extensions (zlib, socket, ...) live
# in libruby.so only, and Essentials needs zlib to load its plugins.
[[ -f $PREFIX/lib/libruby.so.3.1.3 ]] || die "libruby.so.3.1.3 missing"
grep -q 'LIBRUBYARG_SHARED' "$PREFIX/lib/pkgconfig/ruby-3.1.pc" || die "ruby-3.1.pc is not set up for shared linking"

echo "$INPUTS" > "$DEPS/.complete"
log "Dependencies ready in ${PREFIX#"$ROOT"/}"
