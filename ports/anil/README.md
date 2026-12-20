# Pokémon Añil

Port of Pokémon Añil 4.1.1 by LBDS (Pokémon Essentials v21.1) to the R36S.
**The game is not included**: you need your own copy.

## Install

1. Download `anil-<version>.zip` from the repository's releases and copy its
   `ports/` folder to the root of the SD card's roms partition (`EASYROMS`).
   It adds `ports/Pokemon Anil.sh` and `ports/anil/`.
2. Copy the game (the folder with `Game.ini`) into `ports/anil/game/`.
3. Restart EmulationStation and start **Pokemon Anil** from Ports.

The first start puts the game's logo in `ports/images/Pokemon Anil-image.png`,
which Ports shows from then on. Your own picture there stays.

Saves are kept in `/home/ark/.local/share/Pokemon Anil/`, outside the port
folder, so updating the port keeps them. To update, delete
`ports/anil/r36s/` before copying the new `ports/` folder: fixes an older
version had and this one dropped would still load. An older install in
`/roms/ports/mkxp/` can be deleted together with its launcher once this one
runs. If the game doesn't start, `ports/anil/logs/mkxp-z.log` says why.

## Controls

| Button | In the game |
|---|---|
| A | Confirm, talk |
| B | Cancel; the menu |
| X | Run while held; sort the Bag |
| Y, L3 | Page up, page down |
| L1 | Turbo: x1, x2, x2.5 |
| R1 | Box name in the PC |
| R3 | Registered items; search the Bag |
| SELECT+START | Quit |

`ports/anil/controls.txt` sets what each button does: the first start
creates it with the controls above, and updates keep your edits. Edit it and
start the game again: `x = BACK`, for example, opens the menu with X.

## Changes

- Settings: the game's own `mkxp.json` options, plus the fix loader and the
  real height of each text, without which the lower half of the letters is
  cut off, in `ports/anil/mkxp.json`.
- Fixes in `ports/anil/r36s/fixes/`:
  - Tilemap: skips redundant per-frame tile updates while scrolling.
  - Map animations (grass rustling, dust, emotes): made with the sprites they
    show, not 16 each, and kept in place each frame without throwaway
    objects, so tall grass doesn't slow the game down. Each step in tall
    grass plays the rustle once: the game played the same one twice, one
    over the other.
  - Tall grass: stepping into it or out of it no longer reads the
    character's graphic from the SD card again (the following Pokémon's did
    on every such step), and the copy of the graphic with the feet hidden is
    made once for each graphic, instead of on every step into the grass.
  - Game data (terrain, map details, Pokémon): looked up directly, instead
    of each of the map's hundreds of lookups a frame first building a list
    to check its argument against.
  - Fewer throwaway objects each frame, so the game stops less often to
    clear them away (the short pauses while walking): the 150 empty picture
    slots, the turbo's clock at normal speed, and the screen checks of
    people standing still make none.
  - Off-screen characters: as Pokémon Essentials intends, people and
    Pokémon more than two tiles off screen pause until you come near
    (the game kept every one of them moving), which saves most of each
    frame in towns.
  - Characters near the screen: updated in one step instead of through
    five of the game's scripts in turn, and hidden ones (exit arrows,
    invisible walls) leave their hidden sprite and shadow alone, which
    keeps the busier corners of towns smooth.
  - Character sprites and shadows: properties already set aren't set again
    each frame, and shadow checks don't rebuild their name patterns.
  - Trainer bars: repainted only when their darkness changes, instead of on
    every frame while a trainer can see you.
  - Pokémon Centres: no online counter (Cable Club, Mystery Gift: they need
    the internet), furniture in its place.
  - Cerulean Cave: a Wobbuffet heals your Pokémon where Nurse Joy does, and
    stays when she leaves.
  - Typing (names; searching the Bag, Pokédex and PC; mail): always on the
    game's own on-screen keyboard, its "Cursor" text entry, since everything
    else waits for a real keyboard. The option is gone from Options. D-pad
    and A choose, B deletes, X goes to OK. B in an empty box leaves it,
    except in names. Texts other than names hold the 14 characters that
    keyboard shows.
- Patches in `ports/anil/r36s/patches/`, to the game's plugins:
  - Advanced AI off: trainers use Pokémon Essentials' standard AI.
  - Randomizer: 30% of random moves share a type with the Pokémon, not 15%.
- 512 MB of compressed swap while playing, set in `ports/Pokemon Anil.sh`.

## Known issues

- If text looks wrong, an empty file named `no-text-batching` in
  `ports/anil/` draws it as before, with slower menus. Please report it, with
  `ports/anil/logs/`. The same goes for sprites and `no-sprite-batching`.
- Toggling turbo slows the game for about 4 seconds: the game reloads the turbo
  icon from disk on every frame while it is shown.

## Build

The port is `ports/anil/` in the repository: its launcher, settings, fixes
and patches, plus the fixes in `engine/profiles/essentials-v21/`. The
repository's `CONTRIBUTING.md` explains how to build it.

## Licences

The engine is GPLv3 as built; its complete source is attached to the release
this zip comes from. `ports/anil/engine/licenses/` holds every component's
licence. The game belongs to its authors.
