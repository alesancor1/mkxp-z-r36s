# Emulator

Plays a port's game on this machine with the console's engine: the armhf
`mkxp-z` of the port's zip, under qemu-user, drawing with Mesa's software
renderer, in Docker. It shows whether a fix changes what the game does: play
the same input without and with it, then compare every sprite and every
event, each frame, and the screen at chosen frames. A frame takes seconds to
draw, so timings are no measure of the console, but Ruby's compare between
runs, two at a time at most; the objects the game makes a frame are the same
on any machine. There's no gamepad and no sound.

It holds none of a game: it installs the port's zip with your copy of the
game, from `ports/<port>/game/`. `make tools` builds its image, from
`Dockerfile`.

## Comparing

```sh
make <port>
engine/test/emulator/compare.sh <port> <scenario> <fix.rb>...
engine/test/emulator/compare.sh <port> <scenario> .work/<port>-before.zip
```

plays one of the port's scenarios twice at once: without the fixes named, or
from an older zip of the port (copy `dist/<port>.zip` into `.work/` before
changing a fix), and with them. Then `compare.rb` says what differs, here
for a fix that slows running down (lines shortened):

```
.work/emulator/runs/ruta1-grass-without: done after 320 frames
.work/emulator/runs/ruta1-grass-with: done after 320 frames
log         only in ruta1-grass-with: [r36s] run speed fix applied
state.txt   differs on 141 of 320 frames, first on frame 179: 62935 lines only in ...
    ruta1-grass-without: frame 179 player 28,14 3663.7281770710424,1792 display ...
events.txt  differs on 141 of 320 frames, first on frame 179: 524 lines only in ...
    player: @anime_count 0.0476 / 0.0297, @move_speed 5.5 / 5.01, @move_time ...
snap10      the same
snap230     differs in 181171 of 196608 pixels
objects the game made a frame, mean, median (allocs.txt):
          ruta1-grass-without  ruta1-grass-with
    walk  523.9, 483           524.0, 483
    run   757.9, 809           690.5, 647
```

It exits 1 when the game differs. A fix that should change nothing on screen
changes nothing when the frames and the screens are the same; one that
removes duplicate sprites, or changes a speed, shows where the game starts
to differ, and how. The runs are `.work/emulator/runs/<scenario>-without` and
`-with`. `ruby engine/test/emulator/compare.rb <run> <run>` compares any two
runs of the same game, engine and bed.

## Scenarios

A port's scenarios are its `test/emulator/<name>.env` files: the places worth
playing in that game, such as a busy town or tall grass, as settings for the
bed, one a line, `#` for comments. One sets up what the game needs there
with `BED_SETUP`, such as a Pokémon following the player.

## Runs

```sh
engine/test/emulator/bed.sh <port> <run> [<scenario>] [BED_...=value...]
```

`run.sh` installs the zip in the container, adds the bed for the port's
framework (`essentials-v21.rb` for ports with that profile) after the
port's fixes, and runs the engine. The bed starts a new game on a map, puts
the player on the map's longest straight row, and stands, walks and runs
back and forth on it, on a virtual clock (uptime and time of day), so that
every run sees the same times. Settings given after a scenario take the
place of its own. Results go to `.work/emulator/runs/<run>/`: `mkxp-z.log`,
the port's logs, `times.txt` (ms per frame of the main map methods, per
phase) and what the settings ask for:

| Setting | Does |
|---|---|
| `BED_MAP=4` | the map, by id; by default where a new game starts |
| `BED_PHASES=idle:120,walk:240,run:240` | the phases, and their frames |
| `BED_AXIS=y` | up and down the longest column instead |
| `BED_AT=45,7` | from that tile, along the row (or column) through it |
| `BED_FPS=60` | frames per virtual second |
| `BED_STATE=1` | `state.txt`: every sprite, each frame; `2` without where hidden tiles are; `3` only the sprites shown |
| `BED_EVENTS=1` | `events.txt`: the instance variables of the player, each event and each follower, each frame |
| `BED_ALLOCS=1` | `allocs.txt`: the objects the game made a frame, by phase; it times no method, since timing makes objects |
| `BED_SNAP=30,60` | `snapN.raw` (RGBA) and `snapN.size`: the screen at those frames |
| `BED_SETTILE=40` | changes the tile next to the player at that frame |
| `BED_WRAPS=0` | times no method; `tilemap` only the map renderer |
| `BED_FIXES=0` | without the port's fixes |
| `BED_SKIP=25_map_animations.rb` | without those fixes |
| `BED_ZIP=.work/anil-before.zip` | that zip of the port, in the repository, instead of `dist/<port>.zip` |
| `BED_SETUP=ports/anil/test/emulator/follower.rb` | a scenario's setup, loaded after the bed |
| `BED_EXTRA=.work/emulator/probe.rb` | probes, loaded after the setup |
| `BED_TIMEOUT=1800` | seconds before the engine is stopped |
| `R36S_PROFILE=1` | the port's `profile` file |

An error stops the run, and `mkxp-z.log` shows it.

## Probes

A probe is a fix that records what the bed doesn't, such as the time of a
method on each frame. Keep probes in `.work/emulator/`, out of the
repository: they're for one investigation. They load after the bed and the
scenario's setup, so they can prepend to what the bed times,
`Graphics.update` included.
