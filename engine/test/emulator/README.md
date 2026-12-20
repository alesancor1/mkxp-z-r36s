# Emulator

Plays a port's game on this machine with the console's engine: the armhf
`mkxp-z` of the port's zip, under qemu-user, drawing with Mesa's software
renderer, in Docker. It shows whether a fix changes what the game does: play
the same input without and with it, then compare every sprite, each frame,
and the screen at chosen frames. A frame takes seconds to draw, so timings
are no measure of the console, but Ruby's compare between runs, two at a
time at most. There's no gamepad and no sound.

It holds none of a game: it installs the port's zip with your copy of the
game, from `ports/<port>/game/`. `make tools` builds its image, from
`Dockerfile`.

## Runs

```sh
make <port>
engine/test/emulator/bed.sh <port> <run> [BED_...=value...]
```

`run.sh` installs the zip in the container, adds the bed for the port's
framework (`essentials-v21.rb` for ports with that profile) after the
port's fixes, and runs the engine. The bed starts a new game on a map, puts
the player on the map's longest straight row, and stands, walks and runs
back and forth on it, on a virtual clock (uptime and time of day), so that
every run sees the same times. Results go to `.work/emulator/runs/<run>/`:
`mkxp-z.log`, the port's logs, `times.txt` (ms per frame of the main map
methods, per phase) and what the options ask for:

| Option | Does |
|---|---|
| `BED_MAP=4` | the map, by id; by default where a new game starts |
| `BED_PHASES=idle:120,walk:240,run:240` | the phases, and their frames |
| `BED_AXIS=y` | up and down the longest column instead |
| `BED_AT=45,7` | from that tile, along the row (or column) through it |
| `BED_FPS=60` | frames per virtual second |
| `BED_STATE=1` | `state.txt`: every sprite, each frame; `2` without where hidden tiles are; `3` only the sprites shown |
| `BED_SNAP=30,60` | `snapN.raw` (RGBA) and `snapN.size`: the screen at those frames |
| `BED_SETTILE=40` | changes the tile next to the player at that frame |
| `BED_WRAPS=0` | times no method; `tilemap` only the map renderer |
| `BED_FIXES=0` | without the port's fixes |
| `BED_SKIP=25_map_animations.rb` | without those fixes |
| `BED_EXTRA=.work/emulator/probe.rb` | probes, loaded after the bed |
| `BED_TIMEOUT=1800` | seconds before the engine is stopped |
| `R36S_PROFILE=1` | the port's `profile` file |

A fix changes nothing else when the `state.txt` and the snapshots of runs
with the same options match (`cmp`); compare runs of the same game, engine
and bed only. An error stops the run, and `mkxp-z.log` shows it.

## Probes

A probe is a fix that records what the bed doesn't, such as the time of a
method on each frame. Keep probes in `.work/emulator/`, out of the
repository: they're for one investigation. They load after the bed, so they
can prepend to what it times, `Graphics.update` included.
