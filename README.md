# mkxp-z for the R36S

Play RPG Maker XP, VX and VX Ace games on the R36S handheld (ArkOS), with an
[mkxp-z](https://github.com/mkxp-z/mkxp-z) engine built for its CPU and GPU.

| Game | Version | Download |
|---|---|---|
| [Pokémon Añil](ports/anil/) | 4.1.1 | `anil-<version>.zip` |

**The games are not included**: you need your own copy.

## Install

1. Download the game's zip from the
   [releases](https://github.com/alesancor1/mkxp-z-r36s/releases) and copy its
   `ports/` folder to the root of the SD card's roms partition (`EASYROMS`).
   The `README.md` next to it describes the port.
2. Copy your game (the folder with `Game.ini`) into `ports/<game>/game/`.
3. Restart EmulationStation and start the game from Ports.

To update, delete the port's `engine/` and `r36s/` folders, then copy the
new zip's `ports/` folder. The game and your saves stay.

To play a game that isn't listed, use the engine zip (`engine-<version>.zip`):
it is an empty port for any game ([instructions](engine/standalone/README.md)).

## Controls

`SELECT`+`START` quits. The right face button confirms, the bottom one cancels.

## Problems

Logs are in `ports/<game>/logs/`. Creating one of these empty files in
`ports/<game>/` changes how the game starts:

| File | Effect |
|---|---|
| `profile` | Per-second frame timings in `logs/` (timing them slows the game a little) |
| `fps` | Only the frame rate and the time each frame takes, in `logs/mkxp-z.log`, without that slowdown |
| `debug` | Verbose log, plus temperature, CPU and memory samples in `logs/perf.log` |
| `no-zram` | No compressed swap |

When reporting a problem, attach the `logs/` folder.

## Contributing

See [CONTRIBUTING.md](CONTRIBUTING.md).

## Licence

GPLv2 or later ([LICENSE](LICENSE)). The engine includes third-party
components under their own licences; see [NOTICE.md](NOTICE.md). Games belong
to their authors.
