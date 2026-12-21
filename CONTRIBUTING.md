# Contributing

## Layout

The repository holds the engine and one folder per game port; each has its
own build scripts and tests.

```
Makefile             the build
engine/
  build/             build scripts, and the Docker image everything builds in
  sources.lock       every upstream source, pinned by commit or checksum
  patches/           changes to mkxp-z and SDL2, applied in name order
  runtime/           shipped with every port: launch steps, Ruby loader
  profiles/          fixes shared by games on one framework (essentials-v21/)
  standalone/        the engine's own package: an empty port for any game
  test/              its tests, and emulator/: plays a port's game here
ports/
  build/             packaging, script decompiler, reverse-engineering tools, test/
  <id>/              one game: port.env, launcher.sh, mkxp.json, controls.txt,
                     README.md, fixes/, patches/, test/ (emulator/: scenarios)
    game/            your copy of the game, ignored by git
.github/             CI: test and release workflows, and their script
```

Also ignored by git, and recreated by make:

```
dist/                the zips                                 make engine, make <port>
.work/engine/        pinned sources, libraries, engine build  make engine
.work/ports/<id>/    the game's decompiled scripts            make <id> DEV=1
.tools/              REA, Ghidra and their runtimes           make tools
.work/emulator/      the emulator's runs, your probes         engine/test/emulator/bed.sh
```

## Build

Needs `make` and Docker, usable without `sudo`. Copy a zip's `ports/` folder
to the root of the SD card's roms partition.

```sh
make engine          # dist/engine.zip; the first build takes about 15 minutes
make anil            # make engine, then dist/anil.zip, without the game
make anil DEV=1      # dist/anil-dev.zip, with ports/anil/game/: never share it
make test            # lint, then every component's tests
make tools           # reverse-engineering tools (AGENTS.md), the emulator; Linux x64
make clean           # delete dist/ and .work/
```

Everything is built for the R36S's 32-bit ARM userland, with the toolchain
settings in `engine/build/lib.sh`. Logs are in `.work/engine/logs/`.

## Porting a game

1. Put your copy of the game in `ports/<id>/game/`, as its authors ship it.
   Ids are lowercase letters, digits and `_`.
2. Add `port.env`, `launcher.sh`, `mkxp.json`, `controls.txt` and `README.md`
   to `ports/<id>/`, taking `ports/anil/` as the example. `GAME_SHA256` lists
   files that identify the game version: `DEV=1` builds refuse a copy that
   doesn't match. `launcher.sh` goes in `/roms/ports` as `LAUNCHER`, and runs
   the steps in `engine/runtime/launch.sh`. `controls.txt` sets what each
   button does, in the game's own words where it has them: the first start
   copies it next to the game for players to edit, and updates keep it.
   `README.md` goes next to `ports/` in the zip.
3. `make <id> DEV=1`, install it, and play with the `profile` file to find
   what is slow. It times the frame and the map scene; a fix adds the parts
   of the scene to time in its game with
   `R36S.profile { |p| p.wrap(Klass, :meth, :label) }`, as the profiles do.
   Timing each call slows the frame, most where a method runs for every
   event or sprite; the `fps` file instead gives only the engine's frame
   stats, the frame rate players get.
   Reverse-engineer the game to find out why it is slow (see `AGENTS.md`).
4. Change the game in one of two ways. The game's files are never modified:
   both apply in memory when the game starts.
   - `fixes/NN_name.rb`: Ruby that wraps the game's methods once its scripts
     have loaded, or `load_data` to edit its data. Preferred. Start with what
     it changes and why; for a speed-up, why the player sees no difference.
   - `patches/NNNN-name.patch`: changes to the game's scripts, for settings
     and what a fix can't do. `DEV=1` builds decompile the scripts into
     `.work/ports/<id>/scripts/`, a git repository with the original scripts
     and one commit per patch. Edit the files there, then
     `git diff > ports/<id>/patches/NNNN-name.patch`. A patch that doesn't
     match the game is skipped, and logged.
5. Add tests in `ports/<id>/test/`. Play the game without and with the change
   in the emulator, where it has a bed for the game's framework, to check it
   changes nothing else: `engine/test/emulator/compare.sh <id> <scenario>
   <fix.rb>` plays one of the port's scenarios, in `ports/<id>/test/emulator/`,
   and says what differs (`engine/test/emulator/README.md`). Add a scenario
   where the change matters and none plays. Then measure it on the console:
   the emulator's timings aren't the console's.

## Tests

Tests are minitest files named `*_test.rb`, in the `test/` folder of what
they test. Each runs in its own Ruby process. `engine/test/helper.rb` lays out
a port as on the console and loads the engine's scripts; ports' tests use it
too.

## Engine patches

`engine/patches/` holds `git diff` output against the commits pinned in
`engine/sources.lock`, applied in name order, each with a short description
on top. To add one to mkxp-z, after a first `make engine`:

```sh
repo=$PWD
cp -a .work/engine/src/mkxp-z /tmp/mkxp-z && cd /tmp/mkxp-z
git apply "$repo"/engine/patches/mkxp-z/*.patch
git add -A && git -c user.name=x -c user.email=x@x commit -qm base
# edit, then:
git diff > "$repo"/engine/patches/mkxp-z/NNNN-name.patch
```

For SDL2, use `.work/engine/src/sdl2` and `engine/patches/sdl2/`.

## Rules

- Never commit game files or code taken from a game, and never modify a
  game's files. Patches carry a few lines of the game's scripts as context:
  keep them small.
- Commit messages follow [Conventional Commits](https://www.conventionalcommits.org/),
  scoped to the component: `fix(anil): …`, `feat(engine): …`, `build: …`,
  `docs: …`.
- When changing a pin in `engine/sources.lock` or `ports/build/tools.sh`, say
  why in the commit message.
- When adding a component to the engine, add its licence to `NOTICE.md`.
- Run `make test` before pushing.

## Releases

Each push to `main` runs the tests. Nothing is built until a release.

To release a package, run the Release workflow (Actions, Release, Run
workflow) on a branch, with the package, `engine` or a port's id, and a
version (`1.0.0`): the release is tagged `<package>-<version>`
(`anil-1.0.0`). It builds that package alone, without game files, keeps the
zip and the sources as the run's `release` artifact, and publishes them,
tagged at the commit it ran on. The changelog lists the commits since the
package's previous release that changed its files (`paths_of` in
`.github/release.sh`). If the release or the tag exists, it fails before
building, unless *overwrite* is ticked.
