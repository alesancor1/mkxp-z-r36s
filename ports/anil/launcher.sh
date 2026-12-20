#!/bin/bash
# Pokémon Añil for ArkOS: /roms/ports/Pokemon Anil.sh, started from Ports,
# runs the port in /roms/ports/anil/. The steps are in its engine/launch.sh.
# shellcheck source=engine/runtime/launch.sh
source "$(dirname "$(readlink -f "$0")")/anil/engine/launch.sh" || exit 1
performance
zram 512   # compressed swap: the console has 1 GB of memory and no swap
menu_image Graphics/Titles/logo1.png   # the game's logo, in Ports
play
