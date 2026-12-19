#!/usr/bin/env bash
# Package a port folder (one with port.env) as a zip: the port's README.md,
# and ports/ to copy to the root of the SD card's roms partition. ports/ holds
# the port's launcher.sh, as LAUNCHER, and ports/<PORT_DIR>/ with the engine,
# the port's mkxp.json, the Ruby scripts and default controls in r36s/, and
# the game folder, empty unless a game is given. A game is copied as it is,
# and must be the version the port was made for; its scripts are also
# decompiled into .work/ports/<port>/scripts/. Packages with a game are for
# your own console: never share them.
#
#   ports/build/package.sh <port dir> <zip> [<game dir>]
#
# engine/standalone/ is the engine's own port folder: an empty port for any
# game.
# shellcheck source=engine/build/lib.sh
source "$(dirname "${BASH_SOURCE[0]}")/../../engine/build/lib.sh"
shopt -s nullglob
PORT_SRC="${1:-}"; ZIP="${2:-}"; GAME_SRC="${3:-}"
[[ -f $PORT_SRC/port.env && $ZIP == *.zip ]] || die "usage: ports/build/package.sh <port dir> <zip> [<game dir>]"
[[ -z $GAME_SRC || -f $GAME_SRC/Game.ini ]] || die "no game in $GAME_SRC/: copy the game's files there (Game.ini, Data/, ...)"
[[ -f $ENGINE_OUT/BUILDINFO.txt ]] || die "the engine is not built: run make engine"
PROFILES="" OPTIONAL_PROFILES="" GAME_VERSION="" GAME_SHA256=""
# shellcheck disable=SC1090,SC1091
source "$PORT_SRC/port.env"
# The launcher sources its port folder's engine/launch.sh: with another folder
# name it would stop before even starting a log.
grep -qF "/$PORT_DIR/engine/launch.sh" "$PORT_SRC/launcher.sh" \
    || die "$PORT_SRC/launcher.sh must source $PORT_DIR/engine/launch.sh (PORT_DIR in port.env)"
NAME="$(basename "$(cd "$PORT_SRC" && pwd)")"
mkdir -p "$(dirname "$ZIP")"
ZIP="$(cd "$(dirname "$ZIP")" && pwd)/$(basename "$ZIP")"
[[ -z $GAME_SRC ]] || GAME_SRC="$(cd "$GAME_SRC" && pwd)"

check_game() {   # the copy must be the unmodified version this port was made for
    local file sha differs=""
    [[ -n ${GAME_SHA256//[[:space:]]/} ]] || return 0
    while read -r sha file; do
        [[ -n $sha ]] || continue
        if [[ ! -f $GAME_SRC/$file ]] || ! echo "$sha  $GAME_SRC/$file" | sha256sum -c --status -; then
            differs+=" $file"
        fi
    done <<< "$GAME_SHA256"
    [[ -z $differs ]] || die "${GAME_SRC#"$ROOT"/} is not the original $PORT_TITLE $GAME_VERSION (differs:$differs)"
    note "game files match $PORT_TITLE $GAME_VERSION"
}

mkdir -p "$WORK"
STAGE="$(mktemp -d "$WORK/package.XXXXXX")"
trap 'rm -rf "$STAGE"' EXIT
P="$STAGE/ports/$PORT_DIR"
log "Packaging ${ZIP#"$ROOT"/}"
mkdir -p "$P/r36s/fixes"
cp "$PORT_SRC/launcher.sh" "$STAGE/ports/$LAUNCHER"
chmod +x "$STAGE/ports/$LAUNCHER"
cp -a "$ENGINE_OUT" "$P/engine"
cp "$ROOT/engine/runtime/launch.sh" "$P/engine/"   # the steps launchers call
cp "$PORT_SRC/mkxp.json" "$P/"
# Default controls: the first start copies them into the port folder, where
# updates leave the player's edits alone (launch.sh).
cp "$PORT_SRC/controls.txt" "$P/r36s/"
cp "$PORT_SRC/README.md" "$STAGE/"

# Ruby scripts: the loader and profiler, then the fixes, loaded in name order.
cp "$ROOT/engine/runtime/"*.rb "$P/r36s/"
profile_dir() {
    [[ -d $ROOT/engine/profiles/$1 ]] || die "no engine/profiles/$1 (port.env)"
    echo "$ROOT/engine/profiles/$1"
}
for profile in $PROFILES; do cp "$(profile_dir "$profile")/"*.rb "$P/r36s/fixes/"; done
# Optional fixes ship disabled; the README says when to enable them.
if [[ $OPTIONAL_PROFILES == all ]]; then
    OPTIONAL_PROFILES=$(cd "$ROOT/engine/profiles" && find . -mindepth 1 -maxdepth 1 -type d -printf '%f\n' | sort)
fi
for profile in $OPTIONAL_PROFILES; do
    mkdir -p "$P/r36s/optional/$profile"
    cp "$(profile_dir "$profile")/"*.rb "$P/r36s/optional/$profile/"
done
fixes=("$PORT_SRC/fixes/"*.rb)
[[ ${#fixes[@]} -eq 0 ]] || cp "${fixes[@]}" "$P/r36s/fixes/"
# Script patches, applied in memory at startup (engine/runtime/patcher.rb).
patches=("$PORT_SRC/patches/"*.patch)
if [[ ${#patches[@]} -gt 0 ]]; then mkdir -p "$P/r36s/patches"; cp "${patches[@]}" "$P/r36s/patches/"; fi
note "scripts: $(cd "$P/r36s" && find . -name '*.rb' -o -name '*.patch' | sort | sed 's|^\./||' | xargs)"

if [[ -n $GAME_SRC ]]; then
    check_game
    ruby "$ROOT/ports/build/game-scripts.rb" "$GAME_SRC" "$WORK/ports/$NAME/scripts" "${patches[@]}" \
        | sed "s|$ROOT/||; s/^/    /" || note "warning: the console will skip the patches that don't apply"
    ln -s "$GAME_SRC" "$P/game"   # zip stores the files the link points to
else
    mkdir "$P/game"
    echo "Put the game here: the folder with Game.ini, its Data/, Graphics/, Audio/..." \
        > "$P/game/PUT-GAME-FILES-HERE.txt"
fi
rm -f "$ZIP"
(cd "$STAGE" && zip -qr -X "$ZIP" README.md ports)
if [[ -n $GAME_SRC ]]; then log "Ready: ${ZIP#"$ROOT"/}, with the game: never share it"
else log "Ready: ${ZIP#"$ROOT"/}, without game files"; fi
