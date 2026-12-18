#!/usr/bin/env bash
# Build the patched mkxp-z for the console and collect it, with every library
# it needs that the console may lack, into .work/engine/out/: the engine
# folder of every package.
#
# Usage: engine/build/engine.sh
# shellcheck source=engine/build/lib.sh
source "$(dirname "${BASH_SOURCE[0]}")/lib.sh"
[[ -f $DEPS/.complete ]] || die "the libraries are not built; run engine/build/deps.sh"

log "Preparing engine source (mkxp-z + engine/patches/mkxp-z)"
stage_source mkxp-z "$ENGINE_SRC" "$ROOT/engine/patches/mkxp-z/"*.patch

meson_list() { local out="" a; for a in "$@"; do out+="'$a', "; done; printf '[%s]' "${out%, }"; }
read -r -a cpu_flags <<< "$CPU_FLAGS"
cat > "$EWORK/cross.ini" <<EOF
[binaries]
c = '$TRIPLET-gcc'
cpp = '$TRIPLET-g++'
ar = '$TRIPLET-ar'
strip = '$TRIPLET-strip'
pkgconfig = 'pkg-config'
cmake = 'cmake'

[properties]
pkg_config_libdir = ['$PREFIX/lib/pkgconfig']

[built-in options]
c_args = $(meson_list "${cpu_flags[@]}" "-I$PREFIX/include")
cpp_args = $(meson_list "${cpu_flags[@]}" "-I$PREFIX/include")
c_link_args = ['-L$PREFIX/lib']
cpp_link_args = ['-L$PREFIX/lib']
cmake_prefix_path = ['$PREFIX']

[host_machine]
system = 'linux'
cpu_family = '$MESON_CPU_FAMILY'
cpu = 'cortex-a35'
endian = 'little'
EOF

log "Configuring and compiling"
# Inside the source, as upstream builds it: assets are embedded with `xxd -i
# ../assets/<file>`, which names each array after that relative path.
BUILD_DIR="$ENGINE_SRC/build"
INSTALL_DIR="$EWORK/install"
rm -rf "$BUILD_DIR" "$INSTALL_DIR"
export PKG_CONFIG_LIBDIR="$PREFIX/lib/pkgconfig"
mkdir -p "$EWORK/logs"
meson setup "$BUILD_DIR" "$ENGINE_SRC" --cross-file "$EWORK/cross.ini" --prefix=/ \
    -Dgfx_backend=gles -Dworkdir_current=true > "$EWORK/logs/meson.log" 2>&1 \
    || { tail -40 "$EWORK/logs/meson.log"; die "meson setup failed"; }
ninja -C "$BUILD_DIR" > "$EWORK/logs/ninja.log" 2>&1 \
    || { grep -E -B2 -A8 'error' "$EWORK/logs/ninja.log" | head -60; die "compile failed, see ${EWORK#"$ROOT"/}/logs/ninja.log"; }
# Only the binary: upstream's install script copies the build machine's
# libraries with ldd, for desktop builds; the libraries are collected below.
meson install -C "$BUILD_DIR" --destdir "$INSTALL_DIR" --tags runtime > /dev/null
EXE=$(find "$INSTALL_DIR" -type f -name 'mkxp-z.*' | head -1)
[[ -x $EXE ]] || die "engine binary not found after install"

log "Collecting the engine folder"
# meson bakes RUNPATH=$ORIGIN/lib32 into the binary; shipped libraries go
# there.
LIBDIR=$("$TRIPLET-readelf" -d "$EXE" | sed -n 's/.*R\(UN\)\{0,1\}PATH.*\[\$ORIGIN\/\([^]:]*\)\].*/\2/p')
[[ -n $LIBDIR ]] || die "unexpected RUNPATH: $("$TRIPLET-readelf" -d "$EXE" | grep PATH)"
rm -rf "$ENGINE_OUT"; mkdir -p "$ENGINE_OUT/$LIBDIR"
"$TRIPLET-strip" -o "$ENGINE_OUT/mkxp-z" "$EXE"

# Ship every needed library except glibc itself: glibc must be the console's
# own, or its GPU driver fails to load. Anything else missing is an error.
is_glibc() { [[ $1 =~ ^(libc|libm|libdl|libpthread|librt|libutil|libcrypt|libresolv|ld-linux.*)\.so ]]; }
ship_needed() {
    local lib file f
    for lib in $("$TRIPLET-readelf" -d "$1" | sed -n 's/.*NEEDED.*\[\(.*\)\]/\1/p'); do
        is_glibc "$lib" && continue
        [[ -e $ENGINE_OUT/$LIBDIR/$lib ]] && continue
        file=""
        for f in "$PREFIX/lib/$lib" "/usr/$TRIPLET/lib/$lib"; do [[ -e $f ]] && { file=$f; break; }; done
        [[ -n $file ]] || die "$lib is needed but neither built nor in the toolchain"
        "$TRIPLET-strip" -o "$ENGINE_OUT/$LIBDIR/$lib" "$(readlink -f "$file")"
        note "shipping $LIBDIR/$lib"
        ship_needed "$ENGINE_OUT/$LIBDIR/$lib"
    done
}
ship_needed "$ENGINE_OUT/mkxp-z"

# SELECT+START quits to the frontend (see engine/runtime/exitwatch.c).
"$TRIPLET-gcc" -O2 $CPU_FLAGS -Wall -Wextra -o "$ENGINE_OUT/exitwatch" "$ROOT/engine/runtime/exitwatch.c"
"$TRIPLET-strip" "$ENGINE_OUT/exitwatch"

# Licence texts of every component in the package (see NOTICE.md).
copy_licences() {   # <name> <dir> [extra files in dir...]
    local name="$1" dir="$2" f found=0; shift 2
    mkdir -p "$ENGINE_OUT/licenses/$name"
    for f in "$dir"/{LICEN[CS]E,COPYING,COPYRIGHT,NOTICE,BSD,LEGAL}* "${@/#/$dir/}"; do
        [[ -f $f ]] && cp "$f" "$ENGINE_OUT/licenses/$name/" && found=1
    done
    if [[ $found = 0 ]]; then   # libjpeg keeps its terms in README
        [[ -f $dir/README ]] || die "no licence file found for $name"
        cp "$dir/README" "$ENGINE_OUT/licenses/$name/"
    fi
}
while read -r _ name _ _ subs; do
    case $name in
        mkxp-z)   copy_licences "$name" "$SRC/$name" assets/LICENSE.mkxp-z-with-https.txt
                  copy_licences theoraplay "$SRC/$name/src/theoraplay" ;;
        freetype) copy_licences "$name" "$SRC/$name" docs/FTL.TXT ;;
        *)        copy_licences "$name" "$SRC/$name" ;;
    esac
    for sub in ${subs//,/ }; do copy_licences "$name-${sub##*/}" "$SRC/$name/$sub"; done
done < <(lock_entries git; lock_entries tar)
copy_licences mkxp-z-r36s "$ROOT"   # this project: LICENSE, NOTICE.md
note "licences: $(cd "$ENGINE_OUT/licenses" && echo *)"

GLIBC_MAX=$(for f in "$ENGINE_OUT/mkxp-z" "$ENGINE_OUT/$LIBDIR/"*; do "$TRIPLET-objdump" -T "$f"; done \
            | grep -oE 'GLIBC_[0-9.]+' | sort -V -u | tail -1)
{
    echo "target:     R36S, $ARCH ($TRIPLET)"
    echo "cpu flags:  $CPU_FLAGS"
    echo "mkxp-z:     $(lock_entries git | awk '$2 == "mkxp-z" { print $4 }')"
    echo "patches:    $(cd "$ROOT/engine/patches" && echo mkxp-z/*.patch sdl2/*.patch)"
    echo "toolchain:  $("$TRIPLET-gcc" --version | head -1)"
    echo "ships:      $(cd "$ENGINE_OUT/$LIBDIR" && echo *)"
    echo "needs:      $GLIBC_MAX or newer on the console"
} > "$ENGINE_OUT/BUILDINFO.txt"
sed 's/^/    /' "$ENGINE_OUT/BUILDINFO.txt"
note "engine ready in ${ENGINE_OUT#"$ROOT"/}"
