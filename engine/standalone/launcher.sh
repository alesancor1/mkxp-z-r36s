#!/bin/bash
# mkxp-z for ArkOS: /roms/ports/mkxp-z.sh, started from Ports, runs the game in
# /roms/ports/mkxp-z/game/. The steps are in mkxp-z/engine/launch.sh. For a
# second game, copy mkxp-z/ and this file under new names, and put the new
# folder's name in the source line.
# shellcheck source=engine/runtime/launch.sh
source "$(dirname "$(readlink -f "$0")")/mkxp-z/engine/launch.sh" || exit 1
performance
# zram 512   # compressed swap, for games that need more memory than the console's 1 GB
play
