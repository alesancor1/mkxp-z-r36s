# mkxp-z for the R36S

An empty ArkOS port that runs an RPG Maker XP, VX or VX Ace game with
[mkxp-z](https://github.com/mkxp-z/mkxp-z). Source and ready-made game ports:
<https://github.com/alesancor1/mkxp-z-r36s>.

## Install

1. Copy the zip's `ports/` folder to the root of the SD card's roms partition
   (`EASYROMS`). It adds `ports/mkxp-z.sh` and `ports/mkxp-z/`.
2. Copy the game into `ports/mkxp-z/game/`: the folder with `Game.ini`,
   `Data/`, `Graphics/` and `Audio/`.
3. Restart EmulationStation and start **mkxp-z** from Ports. `SELECT`+`START`
   quits.

For more than one game, copy `ports/mkxp-z/` and `ports/mkxp-z.sh` under new
names, and put the new folder's name in the launcher's `source` line.

## Configure

- `ports/mkxp-z/mkxp.json` holds the engine settings; paths in it are
  relative to `game/`. If the game ships its own `mkxp.json`, copy its
  settings here: the game's copy is not read.
- Text cut off at the bottom: set `"fontHeightReporting": 1` and
  `"fontOutlineCrop": false`.
- `ports/mkxp-z/controls.txt` sets what each button does; it explains how.
  The first start creates it, and updates keep your edits.
- Large games: uncomment `zram 512` in `ports/mkxp-z.sh` for 512 MB of
  compressed swap.
- A picture in Ports: put it in `ports/images/mkxp-z-image.png` (named after
  the launcher), or add `menu_image <file in game/>` to `ports/mkxp-z.sh`
  before `play` to copy one from the game the first time it starts.
- Ruby fixes: `.rb` files in `ports/mkxp-z/r36s/fixes/` load in name order
  once the game's scripts have loaded. For Pokémon Essentials v21 games, copy
  `ports/mkxp-z/r36s/optional/essentials-v21/*.rb` there.
- Script patches: `.patch` files in `ports/mkxp-z/r36s/patches/` change the
  game's scripts in memory at startup, without modifying the game. The
  repository's `CONTRIBUTING.md` explains how to make them.

## Troubleshoot

Logs are in `ports/mkxp-z/logs/`. Empty files in `ports/mkxp-z/` change how
it starts:

| File | Effect |
|---|---|
| `profile` | Per-second frame timings in `logs/mkxp-z.log` and `logs/profile.log` (timing them slows the game a little) |
| `fps` | Only the engine's frame stats in `logs/mkxp-z.log`: the frame rate without that slowdown |
| `debug` | Verbose SDL log, plus CPU, temperature and memory samples in `logs/perf.log` |
| `no-zram` | No compressed swap |
| `no-text-batching` | Text drawn one piece at a time, as before: try it if text looks wrong (menus get slower) |
| `no-sprite-batching` | Sprites drawn one at a time, as before: try it if sprites look wrong or out of place (maps get slower) |

Saves go to `game/`, or to `/home/ark/.local/share/<game title>/` for games
that use mkxp-z's data folder (Pokémon Essentials does).

## Licences

The engine is GPLv3 as built; its complete source is attached to the release
this zip comes from. `ports/mkxp-z/engine/licenses/` holds every component's
licence.
